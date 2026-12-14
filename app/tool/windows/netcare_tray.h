#ifndef RUNNER_NETCARE_TRAY_H_
#define RUNNER_NETCARE_TRAY_H_

#include <windows.h>

#include <flutter/flutter_engine.h>

#include <optional>

// The live speed meter in the Windows notification area ("show hidden
// icons"): a tray icon with the download speed, a tooltip with today's data,
// a small panel on click, and a right-click menu.
void NetcareTrayAttach(flutter::FlutterEngine* engine, HWND window);
void NetcareTrayDetach();

// Handles tray clicks, the close button while the meter keeps running, and
// the panel losing focus. Returns a value when the message was handled.
std::optional<LRESULT> NetcareTrayHandle(HWND hwnd, UINT message,
                                         WPARAM wparam, LPARAM lparam);

// True while the window is shown as the small tray panel.
bool NetcareTrayPanelMode();

#endif  // RUNNER_NETCARE_TRAY_H_
