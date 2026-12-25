import SwiftUI

/// 播放页底图背景：歌手写真 5 秒交叉淡入淡出轮播 / 专辑封面 / 纯黑暗夜，可毛玻璃
struct PlayerBackdrop: View {
    let mode: String
    let photos: [String]
    let cover: String
    let blurOn: Bool
    let blurStrength: Double

    @State private var idx = 0
    @State private var shown: String = ""
    @State private var previous: String = ""
    @State private var fade: Double = 1

    private var images: [String] {
        if mode == "artist" && !photos.isEmpty { return photos }
        return cover.isEmpty ? [] : [cover]
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.bgDark
                if mode == "off" || images.isEmpty {
                    LinearGradient(colors: [Color(hex: 0xFF120B22), Theme.bgDark, Color(hex: 0xFF05030A)], startPoint: .top, endPoint: .bottom)
                } else {
                    ZStack {
                        if !previous.isEmpty {
                            bgImage(previous, size: geo.size).opacity(1 - fade)
                        }
                        if !shown.isEmpty {
                            bgImage(shown, size: geo.size).opacity(fade)
                        }
                    }
                    Color.black.opacity(0.5)
                    LinearGradient(colors: [Color.black.opacity(0.4), Color.black.opacity(0.13), Color.black.opacity(0.67)], startPoint: .top, endPoint: .bottom)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .onAppear { resetImages() }
        .onChange(of: images) { _ in resetImages() }
        .task(id: images) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { return }
                let imgs = images
                if imgs.count > 1 {
                    previous = shown
                    idx = (idx + 1) % imgs.count
                    shown = imgs[idx]
                    fade = 0
                    withAnimation(.easeInOut(duration: 1.4)) { fade = 1 }
                }
            }
        }
    }

    private func resetImages() {
        idx = 0
        previous = ""
        shown = images.first ?? ""
        fade = 1
    }

    private func bgImage(_ url: String, size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let phase = (sin(t * Double.pi / 9.0) + 1) / 2
            let scale = 1.04 + 0.10 * phase
            RemoteImage(url: url)
                .frame(width: size.width, height: size.height)
                .clipped()
                .blur(radius: blurOn ? CGFloat(min(60, max(0, blurStrength))) : 0)
                .scaleEffect(scale)
                .opacity(0.9)
        }
    }
}
