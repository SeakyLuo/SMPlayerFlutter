#ifndef RUNNER_POPUP_MENU_H_
#define RUNNER_POPUP_MENU_H_

#include <windows.h>

#include <flutter/encodable_value.h>
#include <flutter/method_result.h>

void ShowPopupMenu(HWND owner, HWND view, const flutter::EncodableMap& arguments,
                   flutter::MethodResult<flutter::EncodableValue>& result);

#endif  // RUNNER_POPUP_MENU_H_
