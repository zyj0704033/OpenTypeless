import Foundation

/// Turns raw trigger-key events into dictation commands.
///
/// - Hold the trigger: record while held, finish on release.
/// - Tap the trigger: hands-free recording, tap again to finish.
/// - Escape cancels. Pressing another key while holding (e.g. Fn+Arrow) means the
///   user wanted a normal shortcut, so the recording is dropped silently.
public struct HotkeyStateMachine: Sendable {
    public enum Event: Equatable, Sendable {
        case triggerDown(TimeInterval)
        case triggerUp(TimeInterval)
        case otherKeyDown
        case escape
        /// The app ended the recording itself (limit reached, error, menu click).
        case reset
        /// The app started a hands-free recording itself (menu click).
        case startedExternally
    }

    public enum Command: Equatable, Sendable {
        case start, finish, cancel
    }

    enum State: Equatable, Sendable {
        case idle
        case held(since: TimeInterval)
        case handsFree
        /// Trigger went down to end a hands-free recording; swallow its release.
        case waitingForRelease
    }

    public var tapThreshold: TimeInterval
    private(set) var state: State = .idle

    public init(tapThreshold: TimeInterval = 0.35) { self.tapThreshold = tapThreshold }

    public var isRecording: Bool {
        switch state {
        case .held, .handsFree: return true
        case .idle, .waitingForRelease: return false
        }
    }

    public mutating func handle(_ event: Event) -> Command? {
        switch (state, event) {
        case (.idle, .triggerDown(let t)):
            state = .held(since: t)
            return .start
        case (.held(let since), .triggerUp(let t)):
            if t - since < tapThreshold {
                state = .handsFree
                return nil
            }
            state = .idle
            return .finish
        case (.handsFree, .triggerDown):
            state = .waitingForRelease
            return .finish
        case (.waitingForRelease, .triggerUp):
            state = .idle
            return nil
        case (.waitingForRelease, .triggerDown(let t)):
            // The release was missed; treat this as a fresh press.
            state = .held(since: t)
            return .start
        case (.held, .otherKeyDown), (.held, .escape):
            state = .waitingForRelease
            return .cancel
        case (.handsFree, .escape):
            state = .idle
            return .cancel
        case (.held, .reset):
            state = .waitingForRelease
            return nil
        case (.handsFree, .reset):
            state = .idle
            return nil
        case (_, .startedExternally):
            state = .handsFree
            return nil
        default:
            return nil
        }
    }
}
