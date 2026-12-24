#ifndef RUNNER_SAATY_IDENTITY_H_
#define RUNNER_SAATY_IDENTITY_H_

// Locked Windows identity for Saaty Desktop.
//
// These strings are part of the shipped contract: the window title, the
// protocol registration and the single-instance lookup all read them from
// here, and the title never changes at runtime (no countdowns, no room codes).
namespace saaty {

// Native Win32 window title. Must stay identical to the value passed to
// Win32Window::Create in main.cpp.
inline constexpr wchar_t kWindowTitle[] = L"Saaty";

// Custom URL scheme, registered per user under HKCU\Software\Classes.
inline constexpr wchar_t kProtocolScheme[] = L"saaty";

// Friendly protocol name Windows shows in the "open with" prompt.
inline constexpr wchar_t kProtocolDescription[] = L"URL:Saaty Protocol";

}  // namespace saaty

#endif  // RUNNER_SAATY_IDENTITY_H_
