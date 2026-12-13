#pragma once

#include <windows.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>

#include <optional>
#include <string>

constexpr UINT kMediaSessionButton = WM_APP + 121;
constexpr UINT kMediaSessionSeek = WM_APP + 122;

struct WindowsMediaSessionState {
  explicit WindowsMediaSessionState(HWND window);
  ~WindowsMediaSessionState();

  static const char* ButtonCommand(WPARAM button);
  void Update(bool playing, const std::wstring& title, const std::wstring& artist,
              const std::wstring& album, const std::wstring& artwork,
              double duration, double progress);

 private:
  using Controls = winrt::Windows::Media::SystemMediaTransportControls;
  Controls controls_{nullptr};
  Controls::ButtonPressed_revoker button_;
  Controls::PlaybackPositionChangeRequested_revoker seek_;
  std::optional<bool> playing_;
  std::wstring title_, artist_, album_, artwork_;
};
