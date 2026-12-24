/// The state of a sign-in that leaves the app for the browser.
///
/// Desktop sign-in hands the user to the browser and gets them back on
/// `saaty://oauth-callback`. Between those two moments the app cannot tell a
/// user who is still typing their password from one who dismissed the browser
/// tab, so the flow has to be explicit: it waits, it can be cancelled, and it
/// gives up after a bounded number of attempts instead of polling a rotating
/// token forever.
enum BrowserFlowStatus {
  /// Nothing is pending: the app is not waiting for a browser.
  idle,

  /// The browser was opened and the app is waiting for the callback.
  waiting,

  /// The user cancelled; nothing should refresh or retry until they try again.
  cancelled,
}

class ExternalBrowserFlow {
  ExternalBrowserFlow({this.maxAttempts = 6});

  /// How many refreshes one waiting period may make before it gives up. A
  /// bounded number keeps a rotating token from being raced indefinitely.
  final int maxAttempts;

  BrowserFlowStatus _status = BrowserFlowStatus.idle;
  int _attempts = 0;

  BrowserFlowStatus get status => _status;

  bool get isWaiting => _status == BrowserFlowStatus.waiting;

  bool get isCancelled => _status == BrowserFlowStatus.cancelled;

  int get attempts => _attempts;

  /// The user was sent to the browser.
  void begin() {
    _status = BrowserFlowStatus.waiting;
    _attempts = 0;
  }

  /// The user gave up, or closed the dialog. Nothing should fire on the next
  /// window focus.
  void cancel() {
    _status = BrowserFlowStatus.cancelled;
    _attempts = 0;
  }

  /// The user asked to try again after cancelling.
  void retry() => begin();

  /// Whether a window refocus should refresh the session.
  ///
  /// This is the gate the ticket asks for: refocusing the app is not, by
  /// itself, a reason to touch the session, and doing it anyway is what races a
  /// rotating token into a silent sign-out.
  bool get shouldRefreshOnResume => isWaiting;

  /// Records one refresh attempt. Returns false when the flow should stop.
  bool registerAttempt() {
    if (!isWaiting) return false;
    _attempts++;
    if (_attempts > maxAttempts) {
      _status = BrowserFlowStatus.idle;
      return false;
    }
    return true;
  }

  /// The sign-in landed.
  void succeed() {
    _status = BrowserFlowStatus.idle;
    _attempts = 0;
  }
}
