import Testing
import QubitCore

@Suite("BP+OSD decoder")
struct BPOSDDecoderTests {
    @Test("Steane color code corrects every single X error")
    func steaneSingleXErrors() {
        let code = CSSCode.steane()
        let decoder = BPOSDDecoder(code: code, prior: 0.05)
        for qubit in 0..<code.qubitCount {
            var xErrors = [Bool](repeating: false, count: code.qubitCount)
            xErrors[qubit] = true

            let correction = decoder.correctX(xErrors: xErrors)
            let residual = zip(xErrors, correction).map { $0 != $1 }

            for check in code.zChecks {
                #expect(check.reduce(false) { $0 != residual[$1] } == false)
            }
            for logical in code.logicalZ {
                #expect(logical.reduce(false) { $0 != residual[$1] } == false)
            }
        }
    }

    @Test("Steane color code corrects every single Z error")
    func steaneSingleZErrors() {
        let code = CSSCode.steane()
        let decoder = BPOSDDecoder(code: code, prior: 0.05)
        for qubit in 0..<code.qubitCount {
            var zErrors = [Bool](repeating: false, count: code.qubitCount)
            zErrors[qubit] = true

            let correction = decoder.correctZ(zErrors: zErrors)
            let residual = zip(zErrors, correction).map { $0 != $1 }

            for check in code.xChecks {
                #expect(check.reduce(false) { $0 != residual[$1] } == false)
            }
            for logical in code.logicalX {
                #expect(logical.reduce(false) { $0 != residual[$1] } == false)
            }
        }
    }

    @Test("CSS engine auto-selects the decoder by code structure")
    func decoderSelection() {
        #expect(CSSErrorCorrection.isGraphlike(.surface(distance: 3)))
        #expect(CSSErrorCorrection.isGraphlike(.repetition(size: 5)))
        #expect(CSSErrorCorrection.isGraphlike(.steane()) == false)
    }

    @Test("Color code rounds run through BP+OSD")
    func colorCodeRound() {
        var engine = CSSErrorCorrection(code: .steane())
        var xErrors = [Bool](repeating: false, count: 7)
        xErrors[3] = true
        let round = engine.process(
            xErrors: xErrors,
            zErrors: [Bool](repeating: false, count: 7)
        )
        #expect(round.logicalFlips.isEmpty)
    }

    @Test("Space-time decoding with no noise has no logical failures")
    func spaceTimeNoNoise() {
        let code = CSSCode.surface(distance: 3)
        let rate = code.spaceTimeLogicalErrorRate(
            dataErrorRate: 0,
            measurementErrorRate: 0,
            rounds: 3,
            trials: 5,
            seed: 1
        )
        #expect(rate == 0)
    }

    @Test("Space-time logical error rate grows with noise")
    func spaceTimeScaling() {
        let code = CSSCode.surface(distance: 3)
        let low = code.spaceTimeLogicalErrorRate(
            dataErrorRate: 0.005,
            measurementErrorRate: 0.005,
            rounds: 3,
            trials: 40,
            seed: 2
        )
        let high = code.spaceTimeLogicalErrorRate(
            dataErrorRate: 0.3,
            measurementErrorRate: 0.3,
            rounds: 3,
            trials: 40,
            seed: 2
        )
        #expect(low < 0.1)
        #expect(high > 0.3)
        #expect(low < high)
    }
}
