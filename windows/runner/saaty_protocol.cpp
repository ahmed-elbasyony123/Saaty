#include "saaty_protocol.h"

#include <windows.h>

#include <string>

#include "saaty_identity.h"

namespace saaty {
namespace {

// Writes |value| as a REG_SZ named |name| (nullptr for the key's default
// value) under |key|.
bool WriteStringValue(HKEY key,
                      const wchar_t* name,
                      const std::wstring& value) {
  const DWORD byte_size =
      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t));
  return ::RegSetValueExW(key, name, 0, REG_SZ,
                          reinterpret_cast<const BYTE*>(value.c_str()),
                          byte_size) == ERROR_SUCCESS;
}

// Creates |subkey| under |parent| and writes |value| as its default value.
bool WriteDefaultValue(HKEY parent,
                       const wchar_t* subkey,
                       const std::wstring& value) {
  HKEY child = nullptr;
  if (::RegCreateKeyExW(parent, subkey, 0, nullptr, REG_OPTION_NON_VOLATILE,
                        KEY_WRITE, nullptr, &child, nullptr) != ERROR_SUCCESS) {
    return false;
  }
  const bool written = WriteStringValue(child, nullptr, value);
  ::RegCloseKey(child);
  return written;
}

// Full path of the running executable, or an empty string on failure.
std::wstring ExecutablePath() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    const DWORD length = ::GetModuleFileNameW(
        nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0) {
      return std::wstring();
    }
    if (length < static_cast<DWORD>(path.size())) {
      path.resize(length);
      return path;
    }
    // Truncated: grow the buffer and ask again.
    path.resize(path.size() * 2);
  }
}

}  // namespace

bool RegisterSaatyProtocol() {
  const std::wstring executable = ExecutablePath();
  if (executable.empty()) {
    return false;
  }

  const std::wstring key_path =
      std::wstring(L"Software\\Classes\\") + kProtocolScheme;

  HKEY protocol_key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, key_path.c_str(), 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr,
                        &protocol_key, nullptr) != ERROR_SUCCESS) {
    return false;
  }

  // "URL Protocol" is what makes Windows treat the key as a protocol handler;
  // its value stays empty by design.
  bool registered = WriteStringValue(protocol_key, L"URL Protocol", L"");
  registered =
      WriteStringValue(protocol_key, nullptr, kProtocolDescription) && registered;
  registered =
      WriteDefaultValue(protocol_key, L"DefaultIcon",
                        L"\"" + executable + L"\",0") &&
      registered;
  registered =
      WriteDefaultValue(protocol_key, L"shell\\open\\command",
                        L"\"" + executable + L"\" \"%1\"") &&
      registered;

  ::RegCloseKey(protocol_key);
  return registered;
}

}  // namespace saaty
