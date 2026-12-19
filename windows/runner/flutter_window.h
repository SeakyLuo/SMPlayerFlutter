#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <map>
#include <memory>
#include <shobjidl.h>
#include <string>
#include <vector>
#include <wrl/client.h>

#include "win32_window.h"

struct DesktopLyricsButton {
  RECT bounds;
  std::string command;
  std::wstring label;
  bool icon;
};

struct WindowsMediaSessionState;

struct DesktopLyricsTooltip {
  RECT bounds;
  std::wstring text;
};

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void RegisterDesktopFeatureChannel();
  void RegisterGlobalMediaHotkeys();
  void UnregisterGlobalMediaHotkeys();
  void SendDesktopCommand(const std::string& command);
  void SendOpenExternalArguments(const std::vector<std::string>& arguments);
  void SendDesktopLyricsBounds();
  void ApplyWindowControlsLight(bool light);
  void UpdateMediaSession(const flutter::EncodableMap& state);
  void EnsureTaskbarToolbar();
  void UpdateTaskbarToolbar(bool active, bool playing);
  void UpdateDesktopLyricsWindow(const flutter::EncodableMap& state);
  void HideDesktopLyricsWindow();
  void DestroyDesktopLyricsWindow();
  void PaintDesktopLyricsWindow();
  void UpdateDesktopLyricsTooltips();
  void RelayDesktopLyricsTooltip(UINT message, WPARAM wparam, LPARAM lparam);
  void DismissDesktopLyricsTooltip();
  void DestroyDesktopLyricsTooltips();
  bool UpdateDesktopLyricsPanelVisibility(POINT point);
  bool UpdateDesktopLyricsButtonHover(POINT point);
  void DismissNativeSplash();
  void PaintNativeSplash();
  static LRESULT CALLBACK DesktopLyricsWindowProc(HWND hwnd, UINT message,
                                                  WPARAM wparam,
                                                  LPARAM lparam);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      desktop_feature_channel_;
  std::unique_ptr<WindowsMediaSessionState> media_session_;
  Microsoft::WRL::ComPtr<ITaskbarList3> taskbar_list_;
  UINT taskbar_button_created_message_ = 0;
  bool taskbar_buttons_added_ = false;
  bool taskbar_media_active_ = false;
  bool taskbar_media_playing_ = false;
  std::wstring taskbar_previous_label_ = L"Previous";
  std::wstring taskbar_play_label_ = L"Play";
  std::wstring taskbar_pause_label_ = L"Pause";
  std::wstring taskbar_next_label_ = L"Next";
  HICON taskbar_previous_icon_ = nullptr;
  HICON taskbar_play_icon_ = nullptr;
  HICON taskbar_pause_icon_ = nullptr;
  HICON taskbar_next_icon_ = nullptr;
  bool native_splash_visible_ = false;
  bool native_splash_night_mode_ = false;
  HWND hot_key_window_ = nullptr;
  HWND desktop_lyrics_window_ = nullptr;
  HWND desktop_lyrics_glass_window_ = nullptr;
  HWND desktop_lyrics_tooltip_window_ = nullptr;
  bool desktop_lyrics_system_glass_active_ = false;
  bool desktop_lyrics_tooltips_active_ = false;
  std::map<UINT_PTR, DesktopLyricsTooltip> desktop_lyrics_tooltips_;
  std::wstring desktop_lyrics_text_;
  std::wstring desktop_lyrics_next_text_;
  std::wstring desktop_lyrics_outgoing_text_;
  std::wstring desktop_lyrics_song_key_;
  int desktop_lyrics_line_index_ = -1;
  double desktop_lyrics_progress_ = 0;
  ULONGLONG desktop_lyrics_line_started_at_ = 0;
  bool desktop_lyrics_double_line_ = false;
  ULONGLONG desktop_lyrics_text_started_at_ = 0;
  ULONGLONG desktop_lyrics_scroll_paused_at_ = 0;
  std::wstring desktop_lyrics_title_;
  std::wstring desktop_lyrics_artist_;
  std::wstring desktop_lyrics_font_family_ = L"Segoe UI";
  COLORREF desktop_lyrics_text_color_ = RGB(74, 168, 255);
  COLORREF desktop_lyrics_stroke_color_ = RGB(17, 17, 17);
  int desktop_lyrics_font_size_ = 28;
  int desktop_lyrics_opacity_ = 88;
  bool desktop_lyrics_locked_ = false;
  bool desktop_lyrics_loading_ = false;
  bool desktop_lyrics_night_mode_ = true;
  bool desktop_lyrics_playing_ = false;
  bool desktop_lyrics_scrolling_ = false;
  bool desktop_lyrics_panel_visible_ = false;
  bool desktop_lyrics_tracking_mouse_leave_ = false;
  std::string desktop_lyrics_hovered_button_command_;
  bool desktop_lyrics_stroke_enabled_ = false;
  std::wstring desktop_lyrics_label_previous_;
  std::wstring desktop_lyrics_label_next_;
  std::wstring desktop_lyrics_label_play_pause_;
  std::wstring desktop_lyrics_offset_label_ = L"0.0s";
  std::wstring desktop_lyrics_label_reset_offset_;
  std::wstring desktop_lyrics_label_delay_;
  std::wstring desktop_lyrics_label_advance_;
  std::wstring desktop_lyrics_label_lock_;
  std::wstring desktop_lyrics_label_unlock_;
  std::wstring desktop_lyrics_label_settings_;
  std::wstring desktop_lyrics_label_close_;
  RECT desktop_lyrics_card_bounds_ = {};
  RECT desktop_lyrics_lyric_hit_bounds_ = {};
  std::vector<DesktopLyricsButton> desktop_lyrics_buttons_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
