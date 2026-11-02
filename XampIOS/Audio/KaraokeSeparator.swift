import Accelerate
import CoreML
import Foundation

/// One actor owns this model. Inference and FFT never run in an audio callback.
final class KaraokeSeparator {
    // Include precision/execution policy in cache identity. The fp16 iOS plans
    // failed the independent PyTorch golden; never reuse their generated audio.
    static let version = "htdemucs-8bc00d6-fp32-v3"
    private let model: MLModel
    private let spectralName: String
    private let timeName: String

    init(modelURL: URL? = nil) throws {
        guard let url = modelURL ?? Bundle.main.url(forResource: "htdemucs_core", withExtension: "mlmodelc") else {
            throw KaraokeError.modelUnavailable
        }
        let configuration = MLModelConfiguration()
        // CPU Core ML still uses Apple's optimized vector kernels. Enable other
        // compute units only after they pass the same device golden, not merely
        // because model loading/prediction succeeds.
        configuration.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: url, configuration: configuration)
        let outputs = model.modelDescription.outputDescriptionsByName
        guard let spectral = outputs.first(where: { $0.value.multiArrayConstraint?.shape.map(\.intValue) == [1, 4, 4, 2048, 336] })?.key,
              let temporal = outputs.first(where: { $0.value.multiArrayConstraint?.shape.map(\.intValue) == [1, 4, 2, 343980] })?.key,
              model.modelDescription.inputDescriptionsByName["mix"] != nil,
              model.modelDescription.inputDescriptionsByName["spec_ri"] != nil else { throw KaraokeError.invalidModel }
        spectralName = spectral; timeName = temporal
    }

    /// Planar normalized stereo in, planar vocal waveform out; caller undoes
    /// whole-song normalization and handles overlap-add. All tensors are bounded.
    func vocals(left: [Float], right: [Float]) throws -> [[Float]] {
        let n = StemDSP.segmentSamples, plane = StemDSP.bins * StemDSP.frames
        guard left.count == n, right.count == n else { throw KaraokeError.invalidAudio }
        try Task.checkCancellation()
        let mix = try MLMultiArray(shape: [1, 2, NSNumber(value: n)], dataType: .float32)
        let spectrum = try MLMultiArray(shape: [1, 4, 2048, 336], dataType: .float32)
        Self.write(left + right, into: mix)
        let l = StemDSP.stft(left), r = StemDSP.stft(right)
        Self.write(l.re + l.im + r.re + r.im, into: spectrum)
        let provider = try MLDictionaryFeatureProvider(dictionary: ["mix": mix, "spec_ri": spectrum])
        let result = try model.prediction(from: provider)
        try Task.checkCancellation()
        guard let spectral = result.featureValue(for: spectralName)?.multiArrayValue,
              let temporal = result.featureValue(for: timeName)?.multiArrayValue else { throw KaraokeError.invalidModel }
        var output: [[Float]] = []
        for channel in 0..<2 {
            let re = try Self.row(spectral, prefix: [0, 3, channel * 2], dimensions: [2048, 336])
            let im = try Self.row(spectral, prefix: [0, 3, channel * 2 + 1], dimensions: [2048, 336])
            guard re.count == plane, im.count == plane else { throw KaraokeError.invalidModel }
            let wave = StemDSP.istft(re: re, im: im)
            let time = try Self.row(temporal, prefix: [0, 3, channel], dimensions: [n])
            let samples = zip(wave, time).map(+)
            guard samples.allSatisfy({ $0.isFinite && abs($0) < 1000 }) else { throw KaraokeError.invalidModel }
            output.append(samples)
        }
        return output
    }

    private static func write(_ values: [Float], into array: MLMultiArray) {
        let shape = array.shape.map(\.intValue)
        let inner = shape.last!
        array.withUnsafeMutableBufferPointer(ofType: Float.self) { pointer, strides in
            for row in 0..<(values.count / inner) {
                var remaining = row, offset = 0
                for dimension in stride(from: shape.count - 2, through: 0, by: -1) {
                    offset += (remaining % shape[dimension]) * strides[dimension]
                    remaining /= shape[dimension]
                }
                for i in 0..<inner { pointer[offset + i * strides.last!] = values[row * inner + i] }
            }
        }
    }

    /// Core ML can return row-padded float16. Never assume contiguous outputs.
    private static func row(_ array: MLMultiArray, prefix: [Int], dimensions: [Int]) throws -> [Float] {
        let shape = array.shape.map(\.intValue)
        guard shape.count == prefix.count + dimensions.count, Array(shape.suffix(dimensions.count)) == dimensions,
              zip(prefix, shape).allSatisfy({ $0 >= 0 && $0 < $1 }) else { throw KaraokeError.invalidModel }
        let count = dimensions.reduce(1, *)
        var output = [Float](repeating: 0, count: count)
        func offset(_ i: Int, strides: [Int]) -> Int {
            var rest = i, offset = zip(prefix, strides).reduce(0) { $0 + $1.0 * $1.1 }
            for d in stride(from: dimensions.count - 1, through: 0, by: -1) {
                offset += (rest % dimensions[d]) * strides[prefix.count + d]
                rest /= dimensions[d]
            }
            return offset
        }
        switch array.dataType {
        case .float16:
            array.withUnsafeBufferPointer(ofType: Float16.self) { pointer in
                let strides = array.strides.map(\.intValue)
                for i in 0..<count { output[i] = Float(pointer[offset(i, strides: strides)]) }
            }
        case .float32:
            array.withUnsafeBufferPointer(ofType: Float.self) { pointer in
                let strides = array.strides.map(\.intValue)
                for i in 0..<count { output[i] = pointer[offset(i, strides: strides)] }
            }
        default: throw KaraokeError.invalidModel
        }
        return output
    }
}
