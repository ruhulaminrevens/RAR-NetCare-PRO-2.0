// winsock2 must come before windows.h for the interface counters.
#include <winsock2.h>
#include <ws2ipdef.h>
#include <iphlpapi.h>
#include <netioapi.h>

#include "netcare_tray.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <shellapi.h>

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

#include "resource.h"

#pragma comment(lib, "iphlpapi.lib")

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr UINT kTrayMessage = WM_APP + 41;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuOpen = 1001;
constexpr UINT kMenuOff = 1002;
constexpr UINT kMenuQuit = 1003;

HWND g_window = nullptr;
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;
bool g_icon_added = false;
bool g_close_to_tray = true;
bool g_panel = false;
bool g_quitting = false;
ULONGLONG g_panel_hidden_at = 0;
LONG_PTR g_saved_style = 0;
LONG_PTR g_saved_ex_style = 0;
RECT g_saved_rect{};
HICON g_icon = nullptr;
std::wstring g_tip = L"RAR NetCare PRO";
std::wstring g_menu_open = L"Open NetCare PRO";
std::wstring g_menu_off = L"Remove from tray";
std::wstring g_menu_quit = L"Quit";
std::wstring g_icon_top;
std::wstring g_icon_bottom;

// The speed as text on the taskbar, beside the show-hidden-icons arrow.
constexpr wchar_t kStripClass[] = L"NetcareTaskbarSpeed";
HWND g_strip = nullptr;
bool g_strip_class = false;
std::wstring g_strip_down;
std::wstring g_strip_up;

std::wstring Widen(const std::string& text) {
  if (text.empty()) {
    return std::wstring();
  }
  const int length = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                         static_cast<int>(text.size()),
                                         nullptr, 0);
  std::wstring wide(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      wide.data(), length);
  return wide;
}

void Invoke(const std::string& method) {
  if (g_channel) {
    g_channel->InvokeMethod(method, nullptr);
  }
}

// Draws two short lines (the speed and its unit) into a tray-sized icon.
HICON MakeIcon(const std::wstring& top, const std::wstring& bottom) {
  if (top.empty()) {
    return nullptr;
  }
  constexpr int kSize = 32;
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = kSize;
  info.bmiHeader.biHeight = -kSize;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HDC screen = GetDC(nullptr);
  HBITMAP color =
      CreateDIBSection(screen, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
  ReleaseDC(nullptr, screen);
  if (color == nullptr || bits == nullptr) {
    return nullptr;
  }
  HDC dc = CreateCompatibleDC(nullptr);
  HGDIOBJ old_bitmap = SelectObject(dc, color);
  ZeroMemory(bits, kSize * kSize * 4);
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, RGB(255, 255, 255));

  HFONT big_font = CreateFontW(-17, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE,
                          DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                          CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY,
                          DEFAULT_PITCH, L"Segoe UI");
  HFONT little_font = CreateFontW(-12, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
                            DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                            CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY,
                            DEFAULT_PITCH, L"Segoe UI");
  HGDIOBJ old_font = SelectObject(dc, big_font);
  RECT upper{0, -2, kSize, 18};
  DrawTextW(dc, top.c_str(), -1, &upper,
            DT_CENTER | DT_SINGLELINE | DT_NOPREFIX | DT_VCENTER);
  SelectObject(dc, little_font);
  RECT lower{0, 17, kSize, kSize};
  DrawTextW(dc, bottom.c_str(), -1, &lower,
            DT_CENTER | DT_SINGLELINE | DT_NOPREFIX | DT_VCENTER);
  SelectObject(dc, old_font);
  DeleteObject(big_font);
  DeleteObject(little_font);
  GdiFlush();

  // Turn the white text into teal with a matching alpha, so it reads on both
  // light and dark taskbars.
  auto* pixels = static_cast<uint8_t*>(bits);
  for (int i = 0; i < kSize * kSize; ++i) {
    uint8_t* pixel = pixels + i * 4;
    uint8_t level = pixel[0];
    if (pixel[1] > level) {
      level = pixel[1];
    }
    if (pixel[2] > level) {
      level = pixel[2];
    }
    pixel[0] = static_cast<uint8_t>(202 * level / 255);
    pixel[1] = static_cast<uint8_t>(234 * level / 255);
    pixel[2] = static_cast<uint8_t>(105 * level / 255);
    pixel[3] = level;
  }
  SelectObject(dc, old_bitmap);
  DeleteDC(dc);

  HBITMAP mask = CreateBitmap(kSize, kSize, 1, 1, nullptr);
  ICONINFO icon_info{};
  icon_info.fIcon = TRUE;
  icon_info.hbmMask = mask;
  icon_info.hbmColor = color;
  HICON icon = CreateIconIndirect(&icon_info);
  DeleteObject(mask);
  DeleteObject(color);
  return icon;
}

void OnTrayClick();
void ShowMenu();

bool LightTaskbar() {
  DWORD value = 0;
  DWORD size = sizeof(value);
  if (RegGetValueW(HKEY_CURRENT_USER,
                   L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\"
                   L"Personalize",
                   L"SystemUsesLightTheme", RRF_RT_REG_DWORD, nullptr, &value,
                   &size) != ERROR_SUCCESS) {
    return false;
  }
  return value != 0;
}

// Full-screen videos, games and presentations hide the taskbar; the speed
// should not float over them.
bool FullScreenNow() {
  QUERY_USER_NOTIFICATION_STATE state = QUNS_ACCEPTS_NOTIFICATIONS;
  if (SHQueryUserNotificationState(&state) != S_OK) {
    return false;
  }
  return state == QUNS_BUSY || state == QUNS_RUNNING_D3D_FULL_SCREEN ||
         state == QUNS_PRESENTATION_MODE;
}

LRESULT CALLBACK StripProc(HWND hwnd, UINT message, WPARAM wparam,
                           LPARAM lparam) {
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_LBUTTONUP:
      OnTrayClick();
      return 0;
    case WM_RBUTTONUP:
      ShowMenu();
      return 0;
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

void HideStrip() {
  if (g_strip != nullptr) {
    DestroyWindow(g_strip);
    g_strip = nullptr;
  }
}

// Where the strip goes: on the taskbar, just before the notification area.
bool StripPlace(RECT* place, double* scale) {
  HWND taskbar = FindWindowW(L"Shell_TrayWnd", nullptr);
  if (taskbar == nullptr || !IsWindowVisible(taskbar)) {
    return false;
  }
  RECT bar{};
  if (!GetWindowRect(taskbar, &bar)) {
    return false;
  }
  MONITORINFO monitor{};
  monitor.cbSize = sizeof(monitor);
  GetMonitorInfo(MonitorFromWindow(taskbar, MONITOR_DEFAULTTOPRIMARY),
                 &monitor);
  RECT shown{};
  // An auto-hidden taskbar sits almost entirely off the screen.
  if (!IntersectRect(&shown, &bar, &monitor.rcMonitor) ||
      (shown.right - shown.left) * (shown.bottom - shown.top) * 2 <
          (bar.right - bar.left) * (bar.bottom - bar.top)) {
    return false;
  }
  *scale = FlutterDesktopGetDpiForHWND(taskbar) / 96.0;
  RECT tray{};
  HWND notify = FindWindowExW(taskbar, nullptr, L"TrayNotifyWnd", nullptr);
  const bool have_tray = notify != nullptr && GetWindowRect(notify, &tray) &&
                         tray.right > tray.left && tray.bottom > tray.top;
  const int gap = static_cast<int>(4 * *scale);
  if (bar.right - bar.left >= bar.bottom - bar.top) {
    const int width = static_cast<int>(86 * *scale);
    const int right =
        have_tray ? tray.left : bar.right - static_cast<int>(240 * *scale);
    *place = RECT{right - width - gap, bar.top, right - gap, bar.bottom};
  } else {
    const int height = static_cast<int>(40 * *scale);
    const int bottom =
        have_tray ? tray.top : bar.bottom - static_cast<int>(300 * *scale);
    *place = RECT{bar.left, bottom - height - gap, bar.right, bottom - gap};
  }
  return true;
}

void ShowStrip() {
  RECT place{};
  double scale = 1.0;
  if (g_strip_down.empty() || FullScreenNow() || !StripPlace(&place, &scale)) {
    if (g_strip != nullptr) {
      ShowWindow(g_strip, SW_HIDE);
    }
    return;
  }
  if (!g_strip_class) {
    WNDCLASSW window_class{};
    window_class.lpfnWndProc = StripProc;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hCursor = LoadCursor(nullptr, IDC_HAND);
    window_class.lpszClassName = kStripClass;
    g_strip_class = RegisterClassW(&window_class) != 0;
  }
  if (g_strip == nullptr) {
    g_strip = CreateWindowExW(
        WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE,
        kStripClass, L"RAR NetCare PRO", WS_POPUP, 0, 0, 1, 1, nullptr,
        nullptr, GetModuleHandle(nullptr), nullptr);
    if (g_strip == nullptr) {
      return;
    }
  }

  const int width = place.right - place.left;
  const int height = place.bottom - place.top;
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* bits = nullptr;
  HDC screen = GetDC(nullptr);
  HDC dc = CreateCompatibleDC(screen);
  HBITMAP bitmap =
      CreateDIBSection(screen, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (bitmap == nullptr || bits == nullptr) {
    DeleteDC(dc);
    ReleaseDC(nullptr, screen);
    return;
  }
  HGDIOBJ old_bitmap = SelectObject(dc, bitmap);
  ZeroMemory(bits, static_cast<size_t>(width) * height * 4);
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, RGB(255, 255, 255));
  HFONT font = CreateFontW(-static_cast<int>(12 * scale), 0, 0, 0,
                           FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                           OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                           ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Segoe UI");
  HGDIOBJ old_font = SelectObject(dc, font);
  const int middle = height / 2;
  const int pad = static_cast<int>(4 * scale);
  RECT upper{pad, 0, width - pad, middle};
  RECT lower{pad, middle, width - pad, height};
  DrawTextW(dc, g_strip_down.c_str(), -1, &upper,
            DT_LEFT | DT_BOTTOM | DT_SINGLELINE | DT_NOPREFIX);
  DrawTextW(dc, g_strip_up.c_str(), -1, &lower,
            DT_LEFT | DT_TOP | DT_SINGLELINE | DT_NOPREFIX);
  SelectObject(dc, old_font);
  DeleteObject(font);
  GdiFlush();

  // White text becomes the taskbar's text color, with premultiplied alpha.
  // Every pixel keeps a little alpha so a click anywhere on it lands here.
  const bool light = LightTaskbar();
  const int red = light ? 20 : 255;
  const int green = light ? 20 : 255;
  const int blue = light ? 20 : 255;
  auto* pixels = static_cast<uint8_t*>(bits);
  const int count = width * height;
  for (int i = 0; i < count; ++i) {
    uint8_t* pixel = pixels + static_cast<size_t>(i) * 4;
    int level = pixel[0];
    if (pixel[1] > level) {
      level = pixel[1];
    }
    if (pixel[2] > level) {
      level = pixel[2];
    }
    if (level < 1) {
      level = 1;
    }
    pixel[0] = static_cast<uint8_t>(blue * level / 255);
    pixel[1] = static_cast<uint8_t>(green * level / 255);
    pixel[2] = static_cast<uint8_t>(red * level / 255);
    pixel[3] = static_cast<uint8_t>(level);
  }

  POINT origin{place.left, place.top};
  SIZE size{width, height};
  POINT source{0, 0};
  BLENDFUNCTION blend{};
  blend.BlendOp = AC_SRC_OVER;
  blend.SourceConstantAlpha = 255;
  blend.AlphaFormat = AC_SRC_ALPHA;
  UpdateLayeredWindow(g_strip, screen, &origin, &size, dc, &source, 0, &blend,
                      ULW_ALPHA);
  SelectObject(dc, old_bitmap);
  DeleteObject(bitmap);
  DeleteDC(dc);
  ReleaseDC(nullptr, screen);
  // The taskbar is topmost too and comes forward when clicked; this brings
  // the speed back above it on the next second.
  SetWindowPos(g_strip, HWND_TOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

void ApplyTray() {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = g_window;
  data.uID = kTrayId;
  data.uFlags = NIF_MESSAGE | NIF_TIP | NIF_ICON | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = g_icon != nullptr
                   ? g_icon
                   : LoadIcon(GetModuleHandle(nullptr),
                              MAKEINTRESOURCE(IDI_APP_ICON));
  wcsncpy_s(data.szTip, g_tip.c_str(), _TRUNCATE);
  if (!g_icon_added) {
    g_icon_added = Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
    data.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &data);
  } else {
    Shell_NotifyIconW(NIM_MODIFY, &data);
  }
}

void RemoveTray() {
  if (!g_icon_added) {
    return;
  }
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = g_window;
  data.uID = kTrayId;
  Shell_NotifyIconW(NIM_DELETE, &data);
  g_icon_added = false;
}

void Restore() {
  if (g_panel) {
    g_panel = false;
    SetWindowLongPtr(g_window, GWL_STYLE, g_saved_style);
    SetWindowLongPtr(g_window, GWL_EXSTYLE, g_saved_ex_style);
    SetWindowPos(g_window, HWND_NOTOPMOST, g_saved_rect.left,
                 g_saved_rect.top, g_saved_rect.right - g_saved_rect.left,
                 g_saved_rect.bottom - g_saved_rect.top,
                 SWP_FRAMECHANGED | SWP_SHOWWINDOW);
  } else {
    ShowWindow(g_window, SW_SHOW);
  }
  if (IsIconic(g_window)) {
    ShowWindow(g_window, SW_RESTORE);
  }
  SetForegroundWindow(g_window);
}

void ShowPanel(int width, int height) {
  if (!g_panel) {
    g_saved_style = GetWindowLongPtr(g_window, GWL_STYLE);
    g_saved_ex_style = GetWindowLongPtr(g_window, GWL_EXSTYLE);
    GetWindowRect(g_window, &g_saved_rect);
    g_panel = true;
  }
  const double scale = FlutterDesktopGetDpiForHWND(g_window) / 96.0;
  const int panel_width = static_cast<int>(width * scale);
  const int panel_height = static_cast<int>(height * scale);
  const int gap = static_cast<int>(12 * scale);
  POINT cursor{};
  GetCursorPos(&cursor);
  MONITORINFO monitor{};
  monitor.cbSize = sizeof(monitor);
  GetMonitorInfo(MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST), &monitor);
  const RECT work = monitor.rcWork;
  const int x = work.right - panel_width - gap;
  // A taskbar at the top leaves the work area below the cursor.
  const int y = cursor.y < work.top ? work.top + gap
                                    : work.bottom - panel_height - gap;
  SetWindowLongPtr(g_window, GWL_STYLE, WS_POPUP | WS_BORDER);
  SetWindowLongPtr(g_window, GWL_EXSTYLE, WS_EX_TOOLWINDOW | WS_EX_TOPMOST);
  SetWindowPos(g_window, HWND_TOPMOST, x, y, panel_width, panel_height,
               SWP_FRAMECHANGED | SWP_SHOWWINDOW);
  SetForegroundWindow(g_window);
}

void Quit() {
  g_quitting = true;
  HideStrip();
  RemoveTray();
  PostMessage(g_window, WM_CLOSE, 0, 0);
}

void OnTrayClick() {
  if (IsWindowVisible(g_window) && !g_panel) {
    Restore();
    return;
  }
  if (g_panel && IsWindowVisible(g_window)) {
    ShowWindow(g_window, SW_HIDE);
    return;
  }
  // A click on the icon first takes focus from the panel and hides it; that
  // click should close the panel, not open it again.
  if (GetTickCount64() - g_panel_hidden_at < 400) {
    return;
  }
  Invoke("panel");
}

void ShowMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kMenuOpen, g_menu_open.c_str());
  AppendMenuW(menu, MF_STRING, kMenuOff, g_menu_off.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuQuit, g_menu_quit.c_str());
  POINT point{};
  GetCursorPos(&point);
  SetForegroundWindow(g_window);
  const UINT command = static_cast<UINT>(
      TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                     point.x, point.y, 0, g_window, nullptr));
  DestroyMenu(menu);
  PostMessage(g_window, WM_NULL, 0, 0);
  if (command == kMenuOpen) {
    Restore();
    Invoke("full");
  } else if (command == kMenuOff) {
    Invoke("off");
  } else if (command == kMenuQuit) {
    Quit();
  }
}

EncodableMap Counters() {
  uint64_t down = 0;
  uint64_t up = 0;
  bool wifi = false;
  bool wired = false;
  bool mobile = false;
  PMIB_IF_TABLE2 table = nullptr;
  if (GetIfTable2(&table) == NO_ERROR && table != nullptr) {
    for (ULONG i = 0; i < table->NumEntries; ++i) {
      const MIB_IF_ROW2& row = table->Table[i];
      if (!row.InterfaceAndOperStatusFlags.HardwareInterface ||
          row.InterfaceAndOperStatusFlags.FilterInterface ||
          row.OperStatus != IfOperStatusUp ||
          row.Type == IF_TYPE_SOFTWARE_LOOPBACK) {
        continue;
      }
      down += row.InOctets;
      up += row.OutOctets;
      if (row.Type == IF_TYPE_IEEE80211) {
        wifi = true;
      } else if (row.Type == IF_TYPE_ETHERNET_CSMACD) {
        wired = true;
      } else if (row.Type == IF_TYPE_WWANPP || row.Type == IF_TYPE_WWANPP2) {
        mobile = true;
      }
    }
    FreeMibTable(table);
  }
  const char* kind = wifi ? "Wi-Fi" : wired ? "Ethernet" : mobile ? "Mobile" : "";
  return EncodableMap{
      {EncodableValue("down"), EncodableValue(static_cast<int64_t>(down))},
      {EncodableValue("up"), EncodableValue(static_cast<int64_t>(up))},
      {EncodableValue("kind"), EncodableValue(std::string(kind))},
      {EncodableValue("connected"), EncodableValue(wifi || wired || mobile)},
  };
}

std::string Text(const EncodableMap* args, const char* key) {
  if (args == nullptr) {
    return std::string();
  }
  const auto found = args->find(EncodableValue(key));
  if (found == args->end()) {
    return std::string();
  }
  const auto* value = std::get_if<std::string>(&found->second);
  return value != nullptr ? *value : std::string();
}

int Number(const EncodableMap* args, const char* key, int fallback) {
  if (args == nullptr) {
    return fallback;
  }
  const auto found = args->find(EncodableValue(key));
  if (found == args->end()) {
    return fallback;
  }
  const auto* value = std::get_if<int32_t>(&found->second);
  return value != nullptr ? *value : fallback;
}

bool Flag(const EncodableMap* args, const char* key) {
  if (args == nullptr) {
    return false;
  }
  const auto found = args->find(EncodableValue(key));
  if (found == args->end()) {
    return false;
  }
  const auto* value = std::get_if<bool>(&found->second);
  return value != nullptr && *value;
}

}  // namespace

bool NetcareTrayPanelMode() { return g_panel; }

void NetcareTrayAttach(flutter::FlutterEngine* engine, HWND window) {
  g_window = window;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      engine->messenger(), "netcare/tray",
      &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const auto* args = std::get_if<EncodableMap>(call.arguments());
        const std::string& name = call.method_name();
        if (name == "counters") {
          result->Success(EncodableValue(Counters()));
        } else if (name == "update") {
          g_tip = Widen(Text(args, "tip"));
          if (Flag(args, "strip")) {
            g_strip_down = Widen(Text(args, "down"));
            g_strip_up = Widen(Text(args, "up"));
            ShowStrip();
          } else {
            HideStrip();
          }
          const std::wstring open = Widen(Text(args, "open"));
          const std::wstring off = Widen(Text(args, "off"));
          const std::wstring quit = Widen(Text(args, "quit"));
          if (!open.empty()) g_menu_open = open;
          if (!off.empty()) g_menu_off = off;
          if (!quit.empty()) g_menu_quit = quit;
          // While a mouse button is held the user may be dragging the icon
          // out of the hidden icons; changing it then cancels the drag.
          if (g_icon_added && (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0) {
            result->Success();
            return;
          }
          const std::wstring top = Widen(Text(args, "top"));
          const std::wstring bottom = Widen(Text(args, "bottom"));
          HICON previous = nullptr;
          if (g_icon == nullptr || top != g_icon_top ||
              bottom != g_icon_bottom) {
            previous = g_icon;
            g_icon = MakeIcon(top, bottom);
            g_icon_top = top;
            g_icon_bottom = bottom;
          }
          ApplyTray();
          if (previous != nullptr) {
            DestroyIcon(previous);
          }
          result->Success();
        } else if (name == "hide") {
          HideStrip();
          RemoveTray();
          if (g_panel || !IsWindowVisible(g_window)) {
            Restore();
          }
          result->Success();
        } else if (name == "closeToTray") {
          g_close_to_tray = Flag(args, "on");
          result->Success();
        } else if (name == "showPanel") {
          ShowPanel(Number(args, "width", 360), Number(args, "height", 260));
          result->Success();
        } else if (name == "restore") {
          Restore();
          result->Success();
        } else if (name == "quit") {
          Quit();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

void NetcareTrayDetach() {
  HideStrip();
  RemoveTray();
  if (g_icon != nullptr) {
    DestroyIcon(g_icon);
    g_icon = nullptr;
  }
  g_channel.reset();
  g_window = nullptr;
}

std::optional<LRESULT> NetcareTrayHandle(HWND hwnd, UINT message,
                                         WPARAM wparam, LPARAM lparam) {
  static const UINT taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
  if (message == taskbar_created && g_icon_added) {
    // Explorer restarted: put the icon back.
    g_icon_added = false;
    ApplyTray();
    return std::nullopt;
  }
  switch (message) {
    case kTrayMessage:
      switch (LOWORD(lparam)) {
        case NIN_SELECT:
        case NIN_KEYSELECT:
          OnTrayClick();
          return 0;
        case WM_CONTEXTMENU:
          ShowMenu();
          return 0;
      }
      return 0;
    case WM_CLOSE:
      if (g_icon_added && g_close_to_tray && !g_quitting) {
        ShowWindow(hwnd, SW_HIDE);
        return 0;
      }
      break;
    case WM_ACTIVATE:
      if (g_panel && LOWORD(wparam) == WA_INACTIVE) {
        ShowWindow(hwnd, SW_HIDE);
        g_panel_hidden_at = GetTickCount64();
      }
      break;
  }
  return std::nullopt;
}
