#include "application_data_path.h"

#include <windows.h>
#include <appmodel.h>
#include <future>
#include <string>
#include <winrt/Windows.Storage.h>
#include <winrt/base.h>

void GetApplicationDataPath(
    flutter::MethodResult<flutter::EncodableValue>& result) {
#ifdef _DEBUG
  // The sparse development identity enables Windows APIs, but development
  // builds must retain the library selected before that identity was added.
  result.Success(flutter::EncodableValue());
  return;
#else
  UINT32 length = 0;
  const LONG status = GetCurrentPackageFullName(&length, nullptr);
  if (status == APPMODEL_ERROR_NO_PACKAGE) {
    result.Success(flutter::EncodableValue());
    return;
  }
  if (status != ERROR_INSUFFICIENT_BUFFER) {
    result.Error("package_identity_error", std::to_string(status));
    return;
  }
  // ApplicationData uses MTA. The runner's platform thread already uses STA.
  try {
    const auto path = std::async(std::launch::async, [] {
      winrt::init_apartment(winrt::apartment_type::multi_threaded);
      try {
        auto path = winrt::to_string(
            winrt::Windows::Storage::ApplicationData::Current().LocalFolder().Path());
        winrt::uninit_apartment();
        return path;
      } catch (...) {
        winrt::uninit_apartment();
        throw;
      }
    }).get();
    result.Success(flutter::EncodableValue(path));
  } catch (const winrt::hresult_error& error) {
    result.Error("application_data_path_error", winrt::to_string(error.message()));
  } catch (const std::exception& error) {
    result.Error("application_data_path_error", error.what());
  }
#endif
}
