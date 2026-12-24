import CoreAudio
import Testing

struct RenderStateTests {
    private static let frames = 256

    @Test func eachOutputKnocksOnceAfterItsOwnWait() {
        let state = RenderState(bufferGroups: [0, 1], groupCount: 2, chirp: [], knocks: [[0.5, 0.25], [0.4, 0.2]], historyFrames: 48_000)
        state.setKnockWait(frames: 10, forGroup: 0)
        state.setKnockWait(frames: 300, forGroup: 1)
        #expect(played(by: state, cycles: 2).allSatisfy { $0.isEmpty }, "Nothing sounds before a knock")

        state.knockCount.add(1, ordering: .releasing)
        #expect(played(by: state, cycles: 4) == [[10, 11], [300, 301]])
        #expect(played(by: state, cycles: 4).allSatisfy { $0.isEmpty }, "It knocks once")
    }

    /// The frames at which each of two mono outputs wasn't silent.
    private func played(by state: RenderState, cycles: Int) -> [[Int]] {
        var sounding: [[Int]] = [[], []]
        let samples = UnsafeMutableBufferPointer<Float>.allocate(capacity: 2 * Self.frames)
        let output = AudioBufferList.allocate(maximumBuffers: 2)
        defer {
            samples.deallocate()
            output.unsafeMutablePointer.deallocate()
        }
        for index in 0..<2 {
            output[index] = AudioBuffer(UnsafeMutableBufferPointer(rebasing: samples[(index * Self.frames)..<((index + 1) * Self.frames)]), numberOfChannels: 1)
        }
        for cycle in 0..<cycles {
            var input = AudioBufferList()
            var time = AudioTimeStamp()
            state.render(input: &input, output: output.unsafeMutablePointer, outputTime: &time)
            for index in 0..<2 {
                sounding[index] += (0..<Self.frames).filter { samples[index * Self.frames + $0] != 0 }.map { cycle * Self.frames + $0 }
            }
        }
        return sounding
    }
}
