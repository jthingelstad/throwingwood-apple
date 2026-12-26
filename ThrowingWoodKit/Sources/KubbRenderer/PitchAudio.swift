#if os(iOS) || os(tvOS)
  import AVFAudio
  import Accelerate

  /// One warm voice per recorded take, plus one for the web's synthesized chord, and
  /// `NeighbourSounds.voices` voices of their own for the Tournament's other pitches (so a
  /// neighbour never takes a voice from the player's own throw).
  @MainActor public final class PitchAudio {
    let engine = AVAudioEngine()
    private struct Voice {
      let node: AVAudioPlayerNode, buffers: [AVAudioPCMBuffer]
      var busyUntil = 0.0
    }
    private var knocks: [Voice] = []
    // The Court's early reflection adds about 14 m of travel to the same sound.
    static let courtDelay = 0.042, courtGain: Float = 0.17
    private var chord: Voice?
    private var last: Int?
    /// The neighbours' voices, panned, each with the gain it is sounding at.
    private var far: [Voice] = []
    private var farGain: [Double] = []
    /// The knock takes lower for the neighbours (NeighbourSounds.rate and landRate, each
    /// at three rates of the player's ± 6% spread), made once.
    private var farTakes: [AVAudioPCMBuffer] = [], landTakes: [AVAudioPCMBuffer] = []
    /// ... and a kubb struck and left standing, a little higher (NeighbourSounds.tapRate).
    private var tapTakes: [AVAudioPCMBuffer] = []
    /// The made sounds (SceneSounds): Techno's hits, floor tones and fall, each also calm
    /// (Reduce Motion), and the Court's foam thud, played on voices of their own.
    private struct Made {
      let hits, floors: [AVAudioPCMBuffer]
      let king: AVAudioPCMBuffer
    }
    private var techno: Made?, calmTechno: Made?
    private var foamThud: AVAudioPCMBuffer?
    private var synth: [Voice] = []
    private var lastSynth: Int?
    static let synthVoices = 4
    /// The emotes' sounds (docs/FEEL.md "Emotes"): the three places mixed sample by sample
    /// on one source node of their own, into the same mixer, so they keep the session's
    /// category (ambient: they mix with the player's music and obey the silent switch) and
    /// the TV's level.
    let emotes = EmoteMixer()

    public init() throws {
      // Render the small rate variations before the pitch opens. Every voice can
      // then join the next mixer quantum without a rate unit or a cold start.
      let hz = 48_000.0
      let format = AVAudioFormat(standardFormatWithSampleRate: hz, channels: 1)!
      for i in 1...9 {
        guard let url = Bundle.module.url(forResource: "Sounds/knock-\(i)", withExtension: "wav")
        else { throw CocoaError(.fileNoSuchFile) }
        let file = try AVAudioFile(forReading: url)
        let source = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: source)
        let buffers = (-6...6).map { percent in
          Self.resample(source, rate: 1 + Double(percent) / 100, format: format)
        }
        knocks.append(voice(buffers))
        for spread in [0.94, 1.0, 1.06] {
          farTakes.append(Self.resample(source, rate: NeighbourSounds.rate * spread, format: format))
          landTakes.append(Self.resample(source, rate: NeighbourSounds.landRate * spread, format: format))
          tapTakes.append(
            Self.resample(source, rate: NeighbourSounds.rate * NeighbourSounds.tapRate * spread, format: format))
        }
      }
      chord = voice([Self.kingChord(hz: hz)])
      func made(calm: Bool) -> Made {
        Made(
          hits: SceneSounds.hitSteps.map { Self.buffer(SceneSounds.technoHit(step: $0, calm: calm), format: format) },
          floors: SceneSounds.floorSteps.map { Self.buffer(SceneSounds.technoFloor(step: $0, calm: calm), format: format) },
          king: Self.buffer(SceneSounds.technoKing(calm: calm), format: format))
      }
      techno = made(calm: false)
      calmTechno = made(calm: true)
      foamThud = Self.buffer(SceneSounds.foamThud(), format: format)
      for _ in 0..<Self.synthVoices { synth.append(voice([foamThud!])) }
      for _ in 0..<NeighbourSounds.voices {
        far.append(voice([landTakes[0]]))
        farGain.append(0)
      }
      let emoteNode = Self.emoteNode(emotes, format: format)
      engine.attach(emoteNode)
      engine.connect(emoteNode, to: engine.mainMixerNode, format: format)
      engine.prepare()
    }

    /// The emotes' node: its render block runs on the audio thread, so it is made outside
    /// the main actor and touches only the mixer.
    nonisolated private static func emoteNode(_ mixer: EmoteMixer, format: AVAudioFormat) -> AVAudioSourceNode {
      AVAudioSourceNode(format: format) { _, _, frames, list -> OSStatus in
        // The source has a single mono buffer. Catalyst does not expose the
        // Swift buffer-list overlay, so use the first AudioBuffer directly.
        if list.pointee.mNumberBuffers > 0,
           let data = list.pointee.mBuffers.mData?.assumingMemoryBound(to: Float.self) {
          mixer.render(UnsafeMutableBufferPointer(start: data, count: Int(frames)))
        }
        return noErr
      }
    }

    /// An emote's sound (`PitchEmotes.soundOut`): started only while the engine runs, so a
    /// paused engine never plays one late.
    public func emote(_ cue: EmoteSoundCue) {
      if case .start = cue, !engine.isRunning { return }
      emotes.play(cue)
    }

    private static func resample(_ source: AVAudioPCMBuffer, rate: Double, format: AVAudioFormat)
      -> AVAudioPCMBuffer
    {
      let step = rate * source.format.sampleRate / format.sampleRate
      let last = Int(source.frameLength) - 1
      let buffer = AVAudioPCMBuffer(
        pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(last) / step) + 1)!
      buffer.frameLength = buffer.frameCapacity
      let input = source.floatChannelData![0]
      let output = buffer.floatChannelData![0]
      for i in 0..<Int(buffer.frameLength) {
        let x = Double(i) * step
        let lo = min(last, Int(x))
        output[i] = input[lo] + Float(x - Double(lo)) * (input[min(lo + 1, last)] - input[lo])
      }
      return buffer
    }

    private static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer {
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, samples.count)))!
      buffer.frameLength = AVAudioFrameCount(samples.count)
      samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
      return buffer
    }

    private func voice(_ buffers: [AVAudioPCMBuffer]) -> Voice {
      let node = AVAudioPlayerNode()
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: buffers[0].format)
      node.prepare(withFrameCount: buffers[0].frameLength)
      return Voice(node: node, buffers: buffers)
    }

    private static func kingChord(hz: Double) -> AVAudioPCMBuffer {
      let format = AVAudioFormat(standardFormatWithSampleRate: hz, channels: 1)!
      let buffer = AVAudioPCMBuffer(
        pcmFormat: format, frameCapacity: AVAudioFrameCount(ceil(0.89 * hz)))!
      buffer.frameLength = buffer.frameCapacity
      let samples = buffer.floatChannelData![0]
      for i in 0..<Int(buffer.frameLength) {
        let now = Double(i) / hz
        var sum = 0.0
        for (frequency, delay) in [(523.25, 0.0), (783.99, 0.07), (1046.5, 0.14)] {
          let t = now - delay
          guard t >= 0 && t < 0.75 else { continue }
          let phase = t * frequency
          let triangle = 1 - 4 * abs((phase + 0.25).truncatingRemainder(dividingBy: 1) - 0.5)
          let gain =
            t < 0.012
            ? 0.18 * t / 0.012
            : 0.18 * pow(0.001 / 0.18, min(1, (t - 0.012) / 0.688))
          sum += triangle * gain
        }
        samples[i] = Float(sum)
      }
      return buffer
    }

    public func start() throws {
      if !engine.isRunning { try engine.start() }
      for v in far where !v.node.isPlaying { v.node.play() }
      for v in knocks where !v.node.isPlaying { v.node.play() }
      for v in synth where !v.node.isPlaying { v.node.play() }
      if let chord, !chord.node.isPlaying { chord.node.play() }
    }

    static func courtKnock(_ dry: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
      let count = Int(dry.frameLength)
      let delay = Int((dry.format.sampleRate * courtDelay).rounded())
      let wet = AVAudioPCMBuffer(pcmFormat: dry.format, frameCapacity: AVAudioFrameCount(count + delay))!
      wet.frameLength = wet.frameCapacity
      let input = dry.floatChannelData![0], output = wet.floatChannelData![0]
      output.update(from: input, count: count)
      (output + count).update(repeating: 0, count: delay)
      var gain = courtGain
      vDSP_vsma(input, 1, &gain, output + delay, 1, output + delay, 1, vDSP_Length(count))
      return wet
    }

    /// `scene` picks the scene's sounds (SceneSounds.kit); `calm` (Reduce Motion) plays
    /// Techno's sounds without their bends and warble.
    public func play(_ sound: PitchSound, scene: String? = nil, calm: Bool = false) {
      guard engine.isRunning else { return }
      let kit = SceneSounds.kit(scene)
      let made = calm ? calmTechno : techno
      switch sound {
      case .knock(let gain):
        if kit == .techno, let hit = made?.hits.randomElement() {
          strikeSynth(hit, gain: gain)
          return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let alternatives = knocks.indices.filter { $0 != last }
        let free = alternatives.filter { knocks[$0].busyUntil <= now }
        guard let i = (free.isEmpty ? alternatives : free).randomElement() else { return }
        let take = knocks[i].buffers.randomElement()!
        let buffer = kit == .hall ? Self.courtKnock(take) : take
        last = i
        knocks[i].busyUntil = now + Double(buffer.frameLength) / buffer.format.sampleRate
        strike(knocks[i], buffer: buffer, gain: gain)
      case .kingChord:
        if kit == .techno, let king = made?.king {
          strikeSynth(king, gain: 1)
        } else if let chord {
          strike(chord, buffer: chord.buffers[0], gain: 1)
        }
      case .count(let gain):
        if let hit = made?.hits.randomElement() { strikeSynth(hit, gain: gain) }
      case .go:
        if let chord { strike(chord, buffer: chord.buffers[0], gain: 1) }
      case .land(let surface, let gain):
        switch surface.landingVoice {
        case .foamThud: if let foamThud { strikeSynth(foamThud, gain: gain) }
        case .gridTone: if let floor = made?.floors.randomElement() { strikeSynth(floor, gain: gain) }
        case nil: break
        }
      }
    }

    /// A made sound on a free synth voice (not the last one used where another is free),
    /// else on the one that frees soonest.
    private func strikeSynth(_ buffer: AVAudioPCMBuffer, gain: Double) {
      guard !synth.isEmpty else { return }
      let now = ProcessInfo.processInfo.systemUptime
      let free = synth.indices.filter { synth[$0].busyUntil <= now && $0 != lastSynth }
      let i = free.randomElement() ?? synth.indices.min { synth[$0].busyUntil < synth[$1].busyUntil }!
      lastSynth = i
      synth[i].busyUntil = now + Double(buffer.frameLength) / buffer.format.sampleRate
      strike(synth[i], buffer: buffer, gain: gain)
    }

    /// A neighbour's sound (NeighbourSounds): a random lower take on a free neighbour
    /// voice, else on the faintest one sounding when this is louder (it is dropped), else
    /// not at all.
    public func play(_ sound: NeighbourSound) {
      guard engine.isRunning, !far.isEmpty else { return }
      let now = ProcessInfo.processInfo.systemUptime
      let buffer = (sound.kind == .land ? landTakes : sound.kind == .tap ? tapTakes : farTakes).randomElement()!
      let gains = far.indices.map { far[$0].busyUntil > now ? Optional(farGain[$0]) : nil }
      guard let i = NeighbourSounds.voice(gains: gains, gain: sound.gain) else { return }
      far[i].busyUntil = now + Double(buffer.frameLength) / buffer.format.sampleRate
      farGain[i] = sound.gain
      far[i].node.pan = Float(sound.pan)
      strike(far[i], buffer: buffer, gain: sound.gain)
    }

    private func strike(_ v: Voice, buffer: AVAudioPCMBuffer, gain: Double) {
      v.node.volume = Float(gain)
      v.node.scheduleBuffer(buffer, at: nil, options: .interrupts)
      if !v.node.isPlaying { v.node.play() }
    }

    /// The throw's sounds stop (a SKIP, a new match); an emote's plays on, as its
    /// animation does.
    public func silence() {
      for i in knocks.indices {
        knocks[i].node.stop()
        if engine.isRunning { knocks[i].node.play() }
        knocks[i].busyUntil = 0
      }
      chord?.node.stop()
      if engine.isRunning { chord?.node.play() }
      for i in synth.indices {
        synth[i].node.stop()
        if engine.isRunning { synth[i].node.play() }
        synth[i].busyUntil = 0
      }
      for i in far.indices {
        far[i].node.stop()
        if engine.isRunning { far[i].node.play() }
        far[i].busyUntil = 0
        farGain[i] = 0
      }
    }

    public func suspend() {
      engine.pause()
      silence()
      emotes.clear()
    }
  }
#endif
