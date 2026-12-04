#ifndef RUNNER_LOLLY_PLATFORM_H_
#define RUNNER_LOLLY_PLATFORM_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <vector>

class LollyPlatform {
 public:
  LollyPlatform(flutter::BinaryMessenger* messenger, HWND dashboard);
  ~LollyPlatform();
  void HandleDashboardMessage(UINT message, WPARAM wparam);

 private:
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;

  void Handle(const flutter::MethodCall<Value>& call,
              std::unique_ptr<flutter::MethodResult<Value>> result);
  static LRESULT CALLBACK Dispatch(HWND window, UINT message, WPARAM wparam,
                                   LPARAM lparam);
  LRESULT WindowMessage(UINT message, WPARAM wparam, LPARAM lparam);
  bool CreateCompanion(const Map& data);
  bool UpdateFrame(const Map& data);
  void SetClickThrough(bool click_through);
  void SaveBounds();
  void BringDashboardForward();
  void ShowNotification(const std::string& body);
  void ClearNotification();

  HWND dashboard_;
  HWND companion_ = nullptr;
  flutter::MethodChannel<Value> channel_;
  std::vector<uint8_t> sound_;
  bool showing_ = false;
  bool click_through_ = false;
  bool tray_icon_ = false;
  bool resizing_ = false;
  int resize_start_x_ = 0;
  int resize_start_width_ = 0;
  int requested_width_ = 240;
};

#endif

