import SwiftUI

enum MainTab: Int, CaseIterable {
    case hall, search, library, settings

    var label: String {
        switch self {
        case .hall: return "乐馆"
        case .search: return "搜索"
        case .library: return "我的"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .hall: return "music.note.house.fill"
        case .search: return "magnifyingglass"
        case .library: return "person.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var hub: PlayerHub
    @State private var tab: MainTab = .hall
    @State private var playerOpen = false
    @State private var queueOpen = false
    @State private var toast: String? = nil
    @State private var toastSeq = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bgDark.ignoresSafeArea()
            Group {
                switch tab {
                case .hall: HallScreen(onSearch: { tab = .search })
                case .search: SearchScreen()
                case .library: LibraryScreen()
                case .settings: SettingsScreen()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 128)

            VStack(spacing: 0) {
                MiniPlayerBar(onOpen: { if hub.current != nil { playerOpen = true } }, onQueue: { queueOpen = true })
                tabBar
            }
            .background(
                Color(hex: 0xF20E0A1A).ignoresSafeArea(edges: .bottom)
            )

            if let t = toast {
                Text(t)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(Color(hex: 0xF22A1B4A))
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.8))
                    .clipShape(Capsule())
                    .shadow(color: Theme.neonPink.opacity(0.3), radius: 12)
                    .padding(.bottom, 150)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .fullScreenCover(isPresented: $playerOpen) {
            FullPlayerView(onQueue: { queueOpen = true })
                .environmentObject(hub)
                .environmentObject(Prefs.shared)
        }
        .sheet(isPresented: $queueOpen) {
            QueueSheet()
                .environmentObject(hub)
                .presentationDetents([.medium, .large])
        }
        .onReceive(hub.$message) { m in
            guard let m = m else { return }
            toastSeq += 1
            let seq = toastSeq
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { toast = m }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                if seq == toastSeq {
                    withAnimation(.easeOut(duration: 0.25)) { toast = nil }
                    hub.message = nil
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.rawValue) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .frame(width: 56, height: 30)
                            .background(tab == t ? Theme.neonPink.opacity(0.16) : Color.clear)
                            .clipShape(Capsule())
                        Text(t.label).font(.system(size: 11, weight: tab == t ? .semibold : .regular))
                    }
                    .foregroundColor(tab == t ? Theme.neonPink : Theme.textDim)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

// MARK: - 迷你播放条（毛玻璃）

struct MiniPlayerBar: View {
    @EnvironmentObject var hub: PlayerHub
    let onOpen: () -> Void
    let onQueue: () -> Void

    var body: some View {
        let song = hub.current
        let progress: CGFloat = hub.durationMs > 0 ? CGFloat(min(1, max(0, Double(hub.positionMs) / Double(hub.durationMs)))) : 0
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color(hex: 0xFF0A0A0A))
                if let s = song, !s.coverUrl.isEmpty {
                    RemoteImage(url: s.coverUrl).clipShape(Circle())
                } else {
                    BrandLogo().clipShape(Circle())
                }
            }
            .frame(width: 46, height: 46)
            .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            .rotationEffect(.degrees(hub.isPlaying ? 360 : 0))
            .animation(hub.isPlaying ? .linear(duration: 18).repeatForever(autoreverses: false) : .default, value: hub.isPlaying)

            VStack(alignment: .leading, spacing: 2) {
                Text(song?.title ?? "碳酸Music")
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                Text(song == nil ? "累了困了？来点碳酸！" : (hub.resolving ? "正在解析音源…" : (song?.artist ?? "")))
                    .font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                if song != nil { hub.togglePlay() }
            } label: {
                ZStack {
                    if hub.resolving {
                        ProgressView().tint(Theme.neonPink)
                    } else {
                        Image(systemName: hub.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 24)).foregroundColor(.white)
                    }
                }
                .frame(width: 46, height: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: onQueue) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 21)).foregroundColor(.white)
                    .frame(width: 44, height: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 9).padding(.trailing, 4)
        .frame(height: 62)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xB32A1B4A), Color(hex: 0xB3181230)], startPoint: .leading, endPoint: .trailing))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 0.8))
        .overlay(alignment: .bottom) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.13))
                    Capsule().fill(LinearGradient(colors: [Theme.neonCyan, Theme.neonPink], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 2)
            .padding(.horizontal, 18)
            .padding(.bottom, 3)
        }
        .shadow(color: Theme.neonPurple.opacity(0.35), radius: 10, y: 4)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}
