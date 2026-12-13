#include "popup_menu.h"

#include <cmath>
#include <memory>
#include <type_traits>
#include <winrt/base.h>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Menu = std::unique_ptr<std::remove_pointer_t<HMENU>,
                             decltype(&::DestroyMenu)>;

Menu BuildMenu(const EncodableList& items) {
  Menu menu(::CreatePopupMenu(), ::DestroyMenu);
  if (!menu) return menu;

  for (const auto& value : items) {
    const auto& item = std::get<EncodableMap>(value);
    if (item.count(EncodableValue("separator")) != 0) {
      if (!::AppendMenuW(menu.get(), MF_SEPARATOR, 0, nullptr)) {
        menu.reset();
        break;
      }
      continue;
    }

    const auto title = winrt::to_hstring(
        std::get<std::string>(item.at(EncodableValue("title"))));
    std::wstring label;
    for (const wchar_t character : title) {
      if (character == L'&') label += L'&';
      label += character;
    }
    UINT flags = MF_STRING;
    if (!std::get<bool>(item.at(EncodableValue("enabled")))) {
      flags |= MF_GRAYED;
    }
    if (std::get<bool>(item.at(EncodableValue("checked")))) {
      flags |= MF_CHECKED;
    }

    const auto children = item.find(EncodableValue("children"));
    if (children != item.end()) {
      auto submenu = BuildMenu(std::get<EncodableList>(children->second));
      if (!submenu ||
          !::AppendMenuW(menu.get(), flags | MF_POPUP,
                         reinterpret_cast<UINT_PTR>(submenu.get()),
                         label.c_str())) {
        menu.reset();
        break;
      }
      submenu.release();
    } else {
      const auto action =
          std::get<int32_t>(item.at(EncodableValue("action")));
      if (!::AppendMenuW(menu.get(), flags, action + 1, label.c_str())) {
        menu.reset();
        break;
      }
    }
  }
  return menu;
}

}  // namespace

void ShowPopupMenu(HWND owner, HWND view, const EncodableMap& arguments,
                   flutter::MethodResult<EncodableValue>& result) {
  auto menu = BuildMenu(
      std::get<EncodableList>(arguments.at(EncodableValue("items"))));
  if (!menu) {
    result.Error("popup_menu_failed", "Could not create the popup menu.");
    return;
  }

  const double scale = ::GetDpiForWindow(view) / 96.0;
  POINT anchor{
      std::lround(std::get<double>(arguments.at(EncodableValue("x"))) * scale),
      std::lround(std::get<double>(arguments.at(EncodableValue("y"))) * scale),
  };
  ::ClientToScreen(view, &anchor);
  const int command = ::TrackPopupMenuEx(
      menu.get(), TPM_RIGHTALIGN | TPM_BOTTOMALIGN | TPM_RETURNCMD | TPM_NONOTIFY,
      anchor.x, anchor.y, owner, nullptr);
  if (command == 0) {
    result.Success();
  } else {
    result.Success(EncodableValue(command - 1));
  }
}
