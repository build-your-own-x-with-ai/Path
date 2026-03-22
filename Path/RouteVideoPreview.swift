import AVKit
import SwiftUI

struct RouteVideoPreview: View {
    let document: RouteShareDocument
    let onShare: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var playbackRate: Float = 1.0
    @State private var isPlaying = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let player {
                    VideoPlayer(player: player)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .frame(maxHeight: 460)
                } else {
                    ProgressView("正在加载视频...")
                        .frame(maxWidth: .infinity, maxHeight: 460)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("播放速度")
                        .font(.headline)

                    HStack(spacing: 10) {
                        ForEach([0.5 as Float, 1.0, 2.0, 4.0], id: \.self) { rate in
                            Button("\(rate, specifier: "%.1f")x") {
                                playbackRate = rate
                                updatePlaybackRate()
                            }
                            .buttonStyle(.bordered)
                            .tint(playbackRate == rate ? .accentColor : nil)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            togglePlayback()
                        } label: {
                            Label(isPlaying ? "暂停" : "播放", systemImage: isPlaying ? "pause.fill" : "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            restartPlayback()
                        } label: {
                            Label("重播", systemImage: "gobackward")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("轨迹视频预览")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") {
                        player?.pause()
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("分享视频") {
                        onShare()
                    }
                }
            }
            .task {
                let player = AVPlayer(url: document.url)
                player.actionAtItemEnd = .pause
                self.player = player
            }
            .onDisappear {
                player?.pause()
            }
        }
    }

    private func togglePlayback() {
        guard let player else {
            return
        }

        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
        }
    }

    private func restartPlayback() {
        guard let player else {
            return
        }

        player.seek(to: .zero)
        player.playImmediately(atRate: playbackRate)
        isPlaying = true
    }

    private func updatePlaybackRate() {
        guard let player, isPlaying else {
            return
        }

        player.rate = playbackRate
    }
}
