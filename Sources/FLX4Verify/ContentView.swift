import SwiftUI
import CoreMIDI
import AVFoundation
import UniformTypeIdentifiers

// FLX4 Verify v0.1 — 最小検証用
// 目的は3つだけ:
//  1. FLX4がCoreMIDIのソースとして見えるか
//  2. ボタン/ノブ/ジョグの生MIDIが届くか（値そのまま表示）
//  3. 音声出力先がFLX4になり、選んだ曲が鳴るか
// ここが通れば、2デッキ化・波形・ライブラリへ育てられる。

final class MIDIMonitor: ObservableObject {
    @Published var sources: [String] = []
    @Published var events: [String] = []
    @Published var lastEvent: String = "—"
    @Published var eventCount: Int = 0

    private var client = MIDIClientRef()
    private var inputPort = MIDIPortRef()
    private var connected: Set<MIDIEndpointRef> = []

    init() {
        MIDIClientCreateWithBlock("FLX4Verify" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        MIDIInputPortCreateWithBlock(client, "FLX4VerifyIn" as CFString, &inputPort) { [weak self] packetList, _ in
            self?.handle(packetList.pointee)
        }
        refresh()
    }

    func refresh() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &name)
            names.append((name?.takeRetainedValue() as String?) ?? "source \(i)")
            if !connected.contains(src) {
                MIDIPortConnectSource(inputPort, src, nil)
                connected.insert(src)
            }
        }
        sources = names
    }

    private func handle(_ list: MIDIPacketList) {
        var packet = list.packet
        for _ in 0..<list.numPackets {
            let length = Int(packet.length)
            let bytes: [UInt8] = withUnsafeBytes(of: packet.data) { Array($0.prefix(length)) }
            if let first = bytes.first, first >= 0x80 {
                let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
                let label = Self.describe(bytes)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.eventCount += 1
                    self.lastEvent = label
                    self.events.insert("\(label)   [\(hex)]", at: 0)
                    if self.events.count > 60 { self.events.removeLast() }
                }
            }
            packet = MIDIPacketNext(&packet).pointee
        }
    }

    static func describe(_ b: [UInt8]) -> String {
        guard let status = b.first else { return "?" }
        let ch = Int(status & 0x0F) + 1
        let d1 = b.count > 1 ? Int(b[1]) : 0
        let d2 = b.count > 2 ? Int(b[2]) : 0
        switch status & 0xF0 {
        case 0x90: return "ch\(ch) NoteOn  #\(d1) vel\(d2)"
        case 0x80: return "ch\(ch) NoteOff #\(d1)"
        case 0xB0: return "ch\(ch) CC #\(d1) = \(d2)"
        case 0xE0: return "ch\(ch) PitchBend \(d1 + (d2 << 7))"
        default:   return String(format: "status %02X", status)
        }
    }
}

final class AudioProbe: ObservableObject {
    @Published var routeText: String = "—"
    @Published var trackName: String = "未選択"
    @Published var isPlaying = false
    private var player: AVAudioPlayer?

    init() { refreshRoute() }

    func refreshRoute() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        let outs = session.currentRoute.outputs.map { "\($0.portName) (\($0.portType.rawValue))" }
        routeText = outs.isEmpty ? "出力なし" : outs.joined(separator: ", ")
            + " / 最大\(session.maximumOutputNumberOfChannels)ch"
    }

    func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.prepareToPlay()
            trackName = url.lastPathComponent
            isPlaying = false
        } catch {
            trackName = "読み込み失敗: \(error.localizedDescription)"
        }
        refreshRoute()
    }

    func toggle() {
        guard let player else { return }
        if player.isPlaying { player.pause(); isPlaying = false }
        else { refreshRoute(); player.play(); isPlaying = true }
    }
}

struct ContentView: View {
    @StateObject private var midi = MIDIMonitor()
    @StateObject private var audio = AudioProbe()
    @State private var picking = false

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                Text("FLX4 Verify").font(.largeTitle.bold())
                GroupBox("① MIDIソース") {
                    VStack(alignment: .leading, spacing: 6) {
                        if midi.sources.isEmpty {
                            Text("見えてない — FLX4の電源とUSB接続を確認")
                                .foregroundStyle(.orange)
                        } else {
                            ForEach(midi.sources, id: \.self) { Text("• \($0)") }
                        }
                        Button("再スキャン") { midi.refresh() }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                GroupBox("② 最後の操作 (\(midi.eventCount)件)") {
                    Text(midi.lastEvent).font(.title2.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                GroupBox("③ 音声出力と再生") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(audio.routeText).font(.callout.monospaced())
                        Text("曲: \(audio.trackName)").lineLimit(1)
                        HStack {
                            Button("曲を選ぶ") { picking = true }
                            Button(audio.isPlaying ? "一時停止" : "再生") { audio.toggle() }
                            Button("出力先を再確認") { audio.refreshRoute() }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer()
            }
            .frame(width: 430)

            VStack(alignment: .leading, spacing: 8) {
                Text("MIDIログ（新しい順）").font(.headline)
                List(midi.events, id: \.self) { Text($0).font(.callout.monospaced()) }
            }
        }
        .padding(24)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { audio.load(url) }
        }
    }
}
