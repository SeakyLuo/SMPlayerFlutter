#include "windows_media_session.h"

#include <shcore.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <chrono>

namespace {
namespace media = winrt::Windows::Media;
namespace streams = winrt::Windows::Storage::Streams;

winrt::Windows::Foundation::TimeSpan TimeSpanFromSeconds(double seconds) {
  return std::chrono::duration_cast<winrt::Windows::Foundation::TimeSpan>(
      std::chrono::duration<double>(std::max(0.0, seconds)));
}
}  // namespace

WindowsMediaSessionState::WindowsMediaSessionState(HWND window) {
  auto interop = winrt::get_activation_factory<
      Controls, ISystemMediaTransportControlsInterop>();
  winrt::check_hresult(interop->GetForWindow(
      window, winrt::guid_of<Controls>(), winrt::put_abi(controls_)));

  // SMTC events can arrive off the Flutter platform thread.
  button_ = controls_.ButtonPressed(
      winrt::auto_revoke, [window](const auto&, const auto& args) {
        ::PostMessageW(window, kMediaSessionButton,
                       static_cast<WPARAM>(args.Button()), 0);
      });
  seek_ = controls_.PlaybackPositionChangeRequested(
      winrt::auto_revoke, [window](const auto&, const auto& args) {
        const auto position = std::chrono::duration_cast<std::chrono::milliseconds>(
            args.RequestedPlaybackPosition());
        ::PostMessageW(window, kMediaSessionSeek, 0,
                       static_cast<LPARAM>(position.count()));
      });
  controls_.IsPlayEnabled(true);
  controls_.IsPauseEnabled(true);
  controls_.IsStopEnabled(true);
  controls_.IsPreviousEnabled(true);
  controls_.IsNextEnabled(true);
}

WindowsMediaSessionState::~WindowsMediaSessionState() {
  try {
    controls_.PlaybackStatus(media::MediaPlaybackStatus::Closed);
    controls_.IsEnabled(false);
    auto updater = controls_.DisplayUpdater();
    updater.ClearAll();
    updater.Update();
  } catch (const winrt::hresult_error& error) {
    ::OutputDebugStringW(error.message().c_str());
  }
}

const char* WindowsMediaSessionState::ButtonCommand(WPARAM button) {
  using Button = media::SystemMediaTransportControlsButton;
  switch (static_cast<Button>(button)) {
    case Button::Play: return "play";
    case Button::Pause: return "pause";
    case Button::Previous: return "previous";
    case Button::Next: return "next";
    case Button::Stop: return "stop";
    default: return nullptr;
  }
}

void WindowsMediaSessionState::Update(
    bool playing, const std::wstring& title, const std::wstring& artist,
    const std::wstring& album, const std::wstring& artwork, double duration,
    double progress) {
  if (!playing_ || title != title_ || artist != artist_ || album != album_ ||
      artwork != artwork_) {
    auto updater = controls_.DisplayUpdater();
    // Lyric changes only update text. Keep the existing thumbnail stream.
    const bool artwork_changed = !playing_ || artwork != artwork_;
    if (artwork_changed) updater.ClearAll();
    updater.Type(media::MediaPlaybackType::Music);
    auto music = updater.MusicProperties();
    music.Title(title);
    music.Artist(artist);
    music.AlbumTitle(album);
    if (artwork_changed && !artwork.empty()) {
      try {
        streams::IRandomAccessStream stream{nullptr};
        winrt::check_hresult(::CreateRandomAccessStreamOnFile(
            artwork.c_str(), STGM_READ | STGM_SHARE_DENY_NONE,
            winrt::guid_of<streams::IRandomAccessStream>(),
            winrt::put_abi(stream)));
        updater.Thumbnail(
            streams::RandomAccessStreamReference::CreateFromStream(stream));
      } catch (const winrt::hresult_error& error) {
        ::OutputDebugStringW(error.message().c_str());
      }
    }
    updater.Update();
    title_ = title;
    artist_ = artist;
    album_ = album;
    artwork_ = artwork;
  }

  if (!playing_) controls_.IsEnabled(true);
  if (playing_ != playing) {
    controls_.PlaybackStatus(playing ? media::MediaPlaybackStatus::Playing
                                     : media::MediaPlaybackStatus::Paused);
    playing_ = playing;
  }

  media::SystemMediaTransportControlsTimelineProperties timeline;
  timeline.StartTime(TimeSpanFromSeconds(0));
  timeline.MinSeekTime(TimeSpanFromSeconds(0));
  timeline.Position(TimeSpanFromSeconds(progress));
  timeline.MaxSeekTime(TimeSpanFromSeconds(duration));
  timeline.EndTime(TimeSpanFromSeconds(duration));
  controls_.UpdateTimelineProperties(timeline);
}
