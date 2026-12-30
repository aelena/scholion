#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <appmodel.h>

#include <string>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

void SetRegistryText(const std::wstring& key, const wchar_t* name,
                     const std::wstring& text) {
  HKEY opened = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, key.c_str(), 0, nullptr, 0,
                        KEY_SET_VALUE, nullptr, &opened,
                        nullptr) != ERROR_SUCCESS) {
    return;
  }
  ::RegSetValueExW(opened, name, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(text.c_str()),
                   static_cast<DWORD>((text.size() + 1) * sizeof(wchar_t)));
  ::RegCloseKey(opened);
}

// Lets scholion:// links open this program, for this user only. Written at
// every start, because the program has no installer and its folder may move.
// The package for the Microsoft Store declares the links itself.
void RegisterLinks() {
  UINT32 name_length = 0;
  if (::GetCurrentPackageFullName(&name_length, nullptr) !=
      APPMODEL_ERROR_NO_PACKAGE) {
    return;
  }
  wchar_t path[32768];
  const DWORD length = ::GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
  if (length == 0 || length == ARRAYSIZE(path)) {
    return;
  }
  const std::wstring key = L"Software\\Classes\\scholion";
  SetRegistryText(key, nullptr, L"URL:Scholion Reader");
  SetRegistryText(key, L"URL Protocol", L"");
  SetRegistryText(key + L"\\shell\\open\\command", nullptr,
                  L"\"" + std::wstring(path, length) + L"\" \"%1\"");
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // A link goes to the window that is open already, if there is one.
  if (::SendAppLinkToInstance()) {
    return EXIT_SUCCESS;
  }
  RegisterLinks();

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1360, 860);
  if (!window.Create(L"Scholion Reader", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
