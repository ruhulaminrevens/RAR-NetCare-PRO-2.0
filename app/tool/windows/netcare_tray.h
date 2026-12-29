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

// Call before the window is created. When the app already runs (often only in
// the tray), brings that one forward and returns true: this start should end.
bool NetcareAlreadyRunning();

// True when Windows started the app at sign-in: stay in the tray, no window.
bool NetcareStartHidden();

// True while the window is shown as the small tray panel.
bool NetcareTrayPanelMode();

#endif  // RUNNER_NETCARE_TRAY_H_
