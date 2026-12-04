#include "lolly_platform.h"

#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <variant>

namespace {
constexpr wchar_t kClassName[] = L"LollyFloatingCompanion";
constexpr UINT kTrayMessage = WM_APP + 88;
constexpr UINT_PTR kTrayTimeout = 173;
constexpr int kTrayId = 1;

using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;

template <class T>
const T* Read(const Map& map, const char* key) {
  auto found = map.find(Value(key));
  return found == map.end() ? nullptr : std::get_if<T>(&found->second);
}

int Integer(const Map& map, const char* key, int fallback) {
  const auto* number = Read<int32_t>(map, key);
  return number ? *number : fallback;
}

std::wstring Wide(const std::string& input) {
  const int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                        input.data(), static_cast<int>(input.size()),
                                        nullptr, 0);
  if (count <= 0) return {};
  std::wstring output(count, L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, input.data(),
                      static_cast<int>(input.size()), output.data(), count);
  return output;
}
}  // namespace

LollyPlatform::LollyPlatform(flutter::BinaryMessenger* messenger, HWND dashboard)
    : dashboard_(dashboard),
      channel_(messenger, "lolly/platform", &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const auto& call, auto result) { Handle(call, std::move(result)); });
}

LollyPlatform::~LollyPlatform() {
  channel_.SetMethodCallHandler(nullptr);
  ClearNotification();
  PlaySoundW(nullptr, nullptr, 0);
  if (companion_) DestroyWindow(companion_);
}

void LollyPlatform::Handle(const flutter::MethodCall<Value>& call,
                          std::unique_ptr<flutter::MethodResult<Value>> result) {
  const auto& name = call.method_name();
  const auto* args = call.arguments();
  const auto* map = args ? std::get_if<Map>(args) : nullptr;
  if (name == "show") {
    if (!map || !CreateCompanion(*map)) {
      result->Error("window", "Could not create the companion window.");
      return;
    }
    showing_ = true;
  } else if (name == "hide") {
    showing_ = false;
    if (companion_) ShowWindow(companion_, SW_HIDE);
  } else if (name == "frame") {
    if (showing_ && (!map || !UpdateFrame(*map))) {
      showing_ = false;
      if (companion_) ShowWindow(companion_, SW_HIDE);
      result->Error("frame", "Could not draw the companion.");
      return;
    }
  } else if (name == "clickThrough") {
    const auto* value = args ? std::get_if<bool>(args) : nullptr;
    SetClickThrough(value && *value);
  } else if (name == "play") {
    const auto* audio = args ? std::get_if<std::vector<uint8_t>>(args) : nullptr;
    if (!audio || audio->size() < 44 || audio->size() > 100000) {
      result->Error("audio", "Invalid PCM data.");
      return;
    }
    PlaySoundW(nullptr, nullptr, 0);
    sound_ = *audio;
    if (!PlaySoundW(reinterpret_cast<LPCWSTR>(sound_.data()), nullptr,
                    SND_MEMORY | SND_ASYNC | SND_NODEFAULT)) {
      result->Error("audio", "Could not play the sound.");
      return;
    }
  } else if (name == "stop") {
    PlaySoundW(nullptr, nullptr, 0);
    sound_.clear();
  } else if (name == "notify") {
    const auto* body = args ? std::get_if<std::string>(args) : nullptr;
    if (body) ShowNotification(*body);
  } else if (name == "cancelNotification") {
    ClearNotification();
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

bool LollyPlatform::CreateCompanion(const Map& data) {
  const int width = std::clamp(Integer(data, "width", 240), 180, 420);
  requested_width_ = width;
  const int height = width * 7 / 8;
  const int margin = 18;
  MONITORINFO monitor{sizeof(MONITORINFO)};
  GetMonitorInfoW(MonitorFromWindow(dashboard_, MONITOR_DEFAULTTONEAREST), &monitor);
  int x = Integer(data, "x", monitor.rcWork.right - width - margin);
  int y = Integer(data, "y", monitor.rcWork.bottom - height - margin);
  const RECT wanted{x, y, x + width, y + height};
  if (const HMONITOR target = MonitorFromRect(&wanted, MONITOR_DEFAULTTONULL)) {
    GetMonitorInfoW(target, &monitor);
  }
  x = std::clamp(x, static_cast<int>(monitor.rcWork.left),
                 std::max(static_cast<int>(monitor.rcWork.left), static_cast<int>(monitor.rcWork.right) - width));
  y = std::clamp(y, static_cast<int>(monitor.rcWork.top),
                 std::max(static_cast<int>(monitor.rcWork.top), static_cast<int>(monitor.rcWork.bottom) - height));
  if (!companion_) {
    const HINSTANCE instance = GetModuleHandleW(nullptr);
    WNDCLASSW kind{};
    kind.lpfnWndProc = LollyPlatform::Dispatch;
    kind.hInstance = instance;
    kind.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    kind.lpszClassName = kClassName;
    if (!RegisterClassW(&kind) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
    companion_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE |
                                  WS_EX_TOPMOST, kClassName, L"Lolly Companion",
                                  WS_POPUP, x, y, width, height, nullptr, nullptr, instance, this);
    if (!companion_) return false;
  }
  SetWindowPos(companion_, HWND_TOPMOST, x, y, width, height, SWP_NOACTIVATE);
  const auto* click = Read<bool>(data, "clickThrough");
  SetClickThrough(click && *click);
  return true;
}

bool LollyPlatform::UpdateFrame(const Map& data) {
  if (!companion_) return false;
  const int width = Integer(data, "width", 0);
  const int height = Integer(data, "height", 0);
  const auto* pixels = Read<std::vector<uint8_t>>(data, "rgba");
  if (width < 180 || width > 420 || height < 150 || height > 370 || !pixels ||
      pixels->size() != static_cast<size_t>(width * height * 4)) return false;
  const int target_width = resizing_ ? requested_width_ : width;
  const int target_height = std::max(1, height * target_width / width);
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = target_width;
  info.bmiHeader.biHeight = -target_height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  HDC screen = GetDC(nullptr);
  if (!screen) return false;
  HDC memory = CreateCompatibleDC(screen);
  if (!memory) {
    ReleaseDC(nullptr, screen);
    return false;
  }
  void* destination = nullptr;
  HBITMAP bitmap = CreateDIBSection(memory, &info, DIB_RGB_COLORS, &destination, nullptr, 0);
  if (!bitmap || !destination) {
    if (bitmap) DeleteObject(bitmap);
    DeleteDC(memory);
    ReleaseDC(nullptr, screen);
    return false;
  }
  auto* bgra = static_cast<uint8_t*>(destination);
  for (int y = 0; y < target_height; ++y) {
    for (int x = 0; x < target_width; ++x) {
      const int from = 4 * (y * height / target_height * width + x * width / target_width);
      const int to = 4 * (y * target_width + x);
      bgra[to] = (*pixels)[from + 2];
      bgra[to + 1] = (*pixels)[from + 1];
      bgra[to + 2] = (*pixels)[from];
      bgra[to + 3] = (*pixels)[from + 3];
    }
  }
  HGDIOBJ old = SelectObject(memory, bitmap);
  POINT source{0, 0};
  SIZE size{target_width, target_height};
  BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
  const bool updated = UpdateLayeredWindow(companion_, screen, nullptr, &size,
                                           memory, &source, 0, &blend, ULW_ALPHA) != FALSE;
  SelectObject(memory, old);
  DeleteObject(bitmap);
  DeleteDC(memory);
  ReleaseDC(nullptr, screen);
  if (updated && !IsWindowVisible(companion_)) ShowWindow(companion_, SW_SHOWNOACTIVATE);
  return updated;
}

void LollyPlatform::SetClickThrough(bool click_through) {
  click_through_ = click_through;
  if (!companion_) return;
  auto style = GetWindowLongPtrW(companion_, GWL_EXSTYLE);
  style = click_through ? style | WS_EX_TRANSPARENT : style & ~WS_EX_TRANSPARENT;
  SetWindowLongPtrW(companion_, GWL_EXSTYLE, style);
}

LRESULT CALLBACK LollyPlatform::Dispatch(HWND window, UINT message, WPARAM wparam,
                                        LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(create->lpCreateParams));
    return DefWindowProcW(window, message, wparam, lparam);
  }
  auto* self = reinterpret_cast<LollyPlatform*>(GetWindowLongPtrW(window, GWLP_USERDATA));
  return self && self->companion_ == window
      ? self->WindowMessage(message, wparam, lparam)
      : DefWindowProcW(window, message, wparam, lparam);
}

LRESULT LollyPlatform::WindowMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_NCHITTEST:
      if (click_through_) return HTTRANSPARENT;
      break;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_LBUTTONDOWN: {
      RECT area{};
      GetClientRect(companion_, &area);
      const int x = GET_X_LPARAM(lparam);
      const int y = GET_Y_LPARAM(lparam);
      if (x > area.right * 4 / 5 && y > area.bottom * 4 / 5) {
        POINT cursor{};
        GetCursorPos(&cursor);
        resize_start_x_ = cursor.x;
        resize_start_width_ = area.right;
        requested_width_ = area.right;
        resizing_ = true;
        SetCapture(companion_);
      } else {
        ReleaseCapture();
        SendMessageW(companion_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
        SaveBounds();
      }
      return 0;
    }
    case WM_MOUSEMOVE:
      if (resizing_) {
        POINT cursor{};
        GetCursorPos(&cursor);
        const int cursor_x = static_cast<int>(cursor.x);
        requested_width_ =
            std::clamp(resize_start_width_ + cursor_x - resize_start_x_, 180, 420);
      }
      return 0;
    case WM_LBUTTONUP:
      if (resizing_) ReleaseCapture();
      return 0;
    case WM_CAPTURECHANGED:
      if (resizing_) {
        resizing_ = false;
        SaveBounds();
      }
      return 0;
    case WM_CONTEXTMENU: {
      POINT point{};
      GetCursorPos(&point);
      HMENU menu = CreatePopupMenu();
      if (!menu) return 0;
      AppendMenuW(menu, MF_STRING, 1, L"Open dashboard");
      AppendMenuW(menu, MF_STRING, 2, L"Quick add task");
      AppendMenuW(menu, MF_STRING, 3, L"Start / pause timer");
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      AppendMenuW(menu, MF_STRING, 4, L"Hide companion");
      SetForegroundWindow(companion_);
      const UINT action = static_cast<UINT>(TrackPopupMenu(
          menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, point.x, point.y, 0, companion_, nullptr));
      DestroyMenu(menu);
      PostMessageW(companion_, WM_NULL, 0, 0);
      if (action == 1 || action == 2) {
        BringDashboardForward();
        channel_.InvokeMethod(action == 1 ? "openDashboard" : "quickAdd", nullptr);
      } else if (action == 3) {
        channel_.InvokeMethod("timer", nullptr);
      } else if (action == 4) {
        SendMessageW(companion_, WM_CLOSE, 0, 0);
      }
      return 0;
    }
    case WM_CLOSE:
      showing_ = false;
      ShowWindow(companion_, SW_HIDE);
      channel_.InvokeMethod("hidden", nullptr);
      return 0;
  }
  return DefWindowProcW(companion_, message, wparam, lparam);
}

void LollyPlatform::SaveBounds() {
  RECT bounds{};
  if (!GetWindowRect(companion_, &bounds)) return;
  channel_.InvokeMethod("bounds", std::make_unique<Value>(Map{
    {Value("x"), Value(static_cast<int>(bounds.left))},
    {Value("y"), Value(static_cast<int>(bounds.top))},
    {Value("width"), Value(requested_width_)},
  }));
}

void LollyPlatform::BringDashboardForward() {
  ShowWindow(dashboard_, IsIconic(dashboard_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(dashboard_);
}

void LollyPlatform::ShowNotification(const std::string& body) {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = dashboard_;
  icon.uID = kTrayId;
  icon.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_INFO;
  icon.uCallbackMessage = kTrayMessage;
  icon.hIcon = LoadIconW(nullptr, IDI_INFORMATION);
  wcscpy_s(icon.szTip, L"Lolly");
  wcscpy_s(icon.szInfoTitle, L"Lolly");
  wcsncpy_s(icon.szInfo, Wide(body).c_str(), _TRUNCATE);
  icon.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
  tray_icon_ = Shell_NotifyIconW(tray_icon_ ? NIM_MODIFY : NIM_ADD, &icon) != FALSE;
  if (tray_icon_) SetTimer(dashboard_, kTrayTimeout, 30000, nullptr);
}

void LollyPlatform::ClearNotification() {
  KillTimer(dashboard_, kTrayTimeout);
  if (!tray_icon_) return;
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = dashboard_;
  icon.uID = kTrayId;
  Shell_NotifyIconW(NIM_DELETE, &icon);
  tray_icon_ = false;
}

void LollyPlatform::HandleDashboardMessage(UINT message, WPARAM wparam) {
  if (message == WM_POWERBROADCAST && wparam == PBT_APMRESUMEAUTOMATIC) {
    channel_.InvokeMethod("resumed", nullptr);
  } else if (message == WM_TIMER && wparam == kTrayTimeout) {
    ClearNotification();
  }
}

