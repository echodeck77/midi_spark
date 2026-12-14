//  LiveBuffer.swift — RENDER→MAIN HAND-OFFS (2026-12-14, Paul: "Shared arrays between the audio thread and the screen"; found by the HOST SAVE RACE
//  ThreadSanitizer soak, `Docs/euclideous-status-log.md`).
//
//  The Router used to publish its display feeds (NOTE VIEW's per-lane rings, the riff live pool, the walk positions, the source status) in plain
//  Swift arrays that the render thread writes and the main thread reads. A Swift array is a reference to a shared, refcounted buffer: while main
//  held or was copying it, the render thread's next write found the buffer not uniquely referenced and COPIED it (a heap allocation on the render
//  thread, invariant 3) and swapped the array's buffer pointer, which main could be reading at that moment (a read of a freed buffer — a crash).
//  Two getters (`euclideousRiffPositions`, `euclideousMaskPositions`) even handed the render thread's own array to main.
//
//  `EuclideousLiveBuffer` is fixed memory: allocated once with the Router, never resized, never replaced (held in a `let`). The render thread writes
//  elements in place; the main thread copies elements out into fresh arrays (`copy(_:)`, which allocates — main thread only). The worst a race can
//  do is a torn or one-window-stale display value, the same contract as `EuclideousLaneStatusStore` (AnswerTab.swift) and Kernel's live words.

final class EuclideousLiveBuffer<T> {
    let count: Int
    private let base: UnsafeMutablePointer<T>

    init(repeating value: T, count: Int) {
        self.count = count
        base = UnsafeMutablePointer<T>.allocate(capacity: count)
        base.initialize(repeating: value, count: count)
    }
    deinit {
        base.deinitialize(count: count)
        base.deallocate()
    }

    /// In-place element access — no allocation, no copy, no uniqueness check (both threads).
    @inline(__always) subscript(i: Int) -> T {
        get { base[i] }
        set { base[i] = newValue }
    }
    var indices: Range<Int> { 0..<count }

    /// Sets every element (render thread: the resets).
    func fill(_ value: T) { for i in 0..<count { base[i] = value } }

    /// MAIN THREAD ONLY (allocates): the first `n` elements (clamped to 0…count) as a fresh array that shares nothing with the buffer.
    func copy(_ n: Int) -> [T] {
        let k = max(0, min(count, n))
        return (0..<k).map { base[$0] }
    }
    /// MAIN THREAD ONLY (allocates): every element as a fresh array.
    func copyAll() -> [T] { copy(count) }
}
