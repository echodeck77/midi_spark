//  FourfoldInputGate.swift
//  The standalone app's MIDI input while STOPPED (2026-12-22). The engine renders only while playing (idle release), so input that arrives while stopped is dropped: it would wait in the AU's event queue and fire on the next PLAY.
//  The one exception is the RELEASE of a key the engine was told is down. Dropped, that key stayed "held" at the next PLAY with nobody holding it. It waits in the queue, in order, and the first render after PLAY takes it.
//  Each such key passes once, so at most 128 messages can ever wait, however long the user plays while stopped.

struct FourfoldInputGate {
    /// Keys the engine believes are down. By note only, because the engine's held-note pool is (`NotePool.noteOff` takes no channel).
    private var down: (UInt64, UInt64) = (0, 0)

    /// Should this complete channel-voice message go to the engine? Called for EVERY message, in arrival order, on CoreMIDI's one receive thread.
    mutating func admits(_ b: UnsafePointer<UInt8>, _ length: Int, playing: Bool) -> Bool {
        let status = b[0] & 0xF0
        guard length >= 3, status == 0x90 || status == 0x80 else { return playing }
        let note = b[1] & 0x7F, bit = UInt64(1) << UInt64(note & 63), high = note >= 64
        if status == 0x90, b[2] > 0 {
            guard playing else { return false }
            if high { down.1 |= bit } else { down.0 |= bit }
            return true
        }
        let wasDown = (high ? down.1 : down.0) & bit != 0
        if high { down.1 &= ~bit } else { down.0 &= ~bit }
        return playing || wasDown
    }
}
