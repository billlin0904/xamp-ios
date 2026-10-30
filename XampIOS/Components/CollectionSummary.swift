import SwiftUI

struct CollectionSummary<Cover: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var subtitle: String
    var detail: String
    @ViewBuilder var cover: () -> Cover
    var body: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .center, spacing: 20))) {
            cover().frame(width: 120, height: 120).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(detail).font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                Text(title).font(.inter(.title2, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }
}

struct CollectionActions: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var tracks: [Track]
    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { VStack(spacing: 12) { actions } }
            else { HStack(spacing: 16) { actions } }
        }
        .disabled(tracks.isEmpty)
    }
    @ViewBuilder private var actions: some View {
        Button {
            if let first = tracks.first {
                model.shuffle = false
                model.select(first, from: tracks)
            }
        } label: {
            Label("Play", systemImage: "play.circle")
                .font(.inter(.subheadline, weight: .medium)).frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Color("OnAccent"))
                .background(Color("PrimaryText"), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(QuietPressStyle()).accessibilityLabel("播放專輯")
        Button {
            if let first = tracks.randomElement() {
                model.shuffle = true
                model.select(first, from: tracks)
            }
        } label: {
            Label("Shuffle", systemImage: "shuffle")
                .font(.inter(.subheadline, weight: .medium)).frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Color("PrimaryText"))
                .background(Color("Surface"), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(QuietPressStyle()).accessibilityLabel("隨機播放專輯")
    }
}

struct CollectionRows: View {
    var tracks: [Track]
    var body: some View {
        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
            TrackRow(track: track, collection: tracks, showArtwork: false, index: index)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 8))
        }
    }
}
