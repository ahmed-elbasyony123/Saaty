#ifndef RUNNER_SAATY_SINGLE_INSTANCE_H_
#define RUNNER_SAATY_SINGLE_INSTANCE_H_

namespace saaty {

// Detects a running Saaty and hands this launch over to it.
//
// When another instance exists, its window is restored, un-hidden from the
// tray and focused, and the saaty:// link on this command line (if any) is
// forwarded to it through app_links' WM_COPYDATA channel. Returns true when
// the launch was forwarded, in which case the caller must exit immediately
// without creating a window.
bool ForwardLaunchToRunningInstance();

}  // namespace saaty

#endif  // RUNNER_SAATY_SINGLE_INSTANCE_H_
