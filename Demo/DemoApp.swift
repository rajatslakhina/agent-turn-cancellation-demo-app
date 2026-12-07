import SwiftUI
import TurnScope
import TurnScopeUI

@main
struct DemoApp: App {
    /// Compiled into this build, owned by the app rather than the library: how long a Stop may wait for
    /// a tool that already passed its point of no return, and how long one turn may run at most.
    /// `send_invites` needs about 1.5 s after it commits, so a 3 s grace lets it report back;
    /// `-postCommitGrace 1` makes the grace shorter than the send, to show `.outcomeUnknown`.
    private static let sessionConfiguration: AgentSession.Configuration = {
        var configuration = AgentSession.Configuration()
        configuration.postCommitGrace = LaunchOptions.postCommitGrace ?? .seconds(3)
        configuration.turnDeadline = .seconds(60)
        return configuration
    }()

    /// Owned here, once per app launch, so re-creating the view never creates a second session.
    @State private var console = AgentConsoleModel(
        options: ConsoleOptions(
            autoStop: LaunchOptions.autoStop,
            followUp: LaunchOptions.followUp,
            slowSearch: LaunchOptions.slowSearch
        ),
        configuration: DemoApp.sessionConfiguration
    )

    var body: some Scene {
        WindowGroup {
            AgentConsoleView(model: console, autoStart: LaunchOptions.autoStart, pane: LaunchOptions.pane)
        }
    }
}

/// Launch arguments, so each scenario can be reproduced (and screenshotted) without tapping:
///
///     -autoStop off|duringStream|duringSearch|duringHold|beforeCommit|afterCommit   when the app taps Stop itself
///     -followUp YES          after a stopped turn, ask "Did the invite go out?"
///     -autoStart YES         send the first prompt on launch
///     -pane conversation|nextRequest
///     -postCommitGrace 1     seconds a stop waits for a committed tool (default 3)
///     -slowSearch YES        search_restaurants overruns its deadline
///
/// With no arguments the app waits for you to tap Send and Stop yourself.
enum LaunchOptions {
    private static var defaults: UserDefaults { .standard }

    static var autoStop: AutoStop {
        defaults.string(forKey: "autoStop").flatMap(AutoStop.init(rawValue:)) ?? .off
    }

    static var followUp: Bool { defaults.bool(forKey: "followUp") }
    static var autoStart: Bool { defaults.bool(forKey: "autoStart") }
    static var slowSearch: Bool { defaults.bool(forKey: "slowSearch") }

    /// `nil` unless a positive, finite number of seconds was passed; the library clamps it to 1 ms ... 1 h.
    static var postCommitGrace: Duration? {
        let seconds = defaults.double(forKey: "postCommitGrace")
        guard seconds.isFinite, seconds > 0 else { return nil }
        return .milliseconds(Int64(min(seconds, 3_600) * 1_000))  // bounded, so the Int64 conversion cannot trap
    }

    static var pane: AgentConsoleView.Pane {
        switch defaults.string(forKey: "pane") {
        case "nextRequest": return .nextRequest
        default: return .conversation
        }
    }
}
