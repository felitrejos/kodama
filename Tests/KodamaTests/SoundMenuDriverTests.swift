import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SoundMenuDriverTests {
    private func model() -> KodamaModel {
        KodamaModel(previewOutputs: [], apps: [], settings: KodamaSettings(), defaultOutputID: nil)
    }

    private func finish(_ model: KodamaModel) async {
        while model.soundMenu.isInstalling {
            await Task.yield()
        }
    }

    @Test func cancellingThePasswordPromptShowsNoProblem() async {
        let model = model()
        model.soundMenu.run { throw CancellationError() }
        await finish(model)
        #expect(model.problems.current == nil)
    }

    @Test func aFailedChangeSaysWhatWentWrong() async {
        let model = model()
        model.soundMenu.run { throw KodamaOutputError.failed }
        await finish(model)
        #expect(model.problems.problem(about: .general)?.message == "Couldn't set up Kodama's output.")
    }

    @Test func aFailedChangeIsReportedOutsideThePanel() async {
        let model = model()
        var reported: [String] = []
        model.soundMenu.failed = { reported.append($0) }
        model.soundMenu.run { throw KodamaOutputError.failed }
        await finish(model)
        #expect(reported == ["Couldn't set up Kodama's output."])
    }

    @Test func launchAsksOnlyToUpdateAnOutdatedDriverUntilAnswered() {
        #expect(!PreviewData.model(kodamaOutputStatus: .notInstalled).soundMenu.offersUpdate)
        #expect(!PreviewData.model(kodamaOutputStatus: .installed).soundMenu.offersUpdate)
        var settings = PreviewData.settings
        settings.skippedDriverVersion = "an older version"
        let model = KodamaModel(previewOutputs: [PreviewData.speakers], apps: [], settings: settings, defaultOutputID: PreviewData.speakers.id, kodamaOutputStatus: .outdated)
        #expect(model.soundMenu.offersUpdate)
        model.soundMenu.skipUpdate()
        #expect(!model.soundMenu.offersUpdate)
    }
}
