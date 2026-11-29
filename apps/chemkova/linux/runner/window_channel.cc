// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "window_channel.h"

#include <cstring>

static void handle_call(FlMethodChannel* channel, FlMethodCall* call,
                        gpointer user_data) {
  GtkWindow* window = GTK_WINDOW(user_data);
  FlValue* args = fl_method_call_get_args(call);
  if (strcmp(fl_method_call_get_name(call), "setTitle") != 0 ||
      fl_value_get_type(args) != FL_VALUE_TYPE_STRING) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  gtk_window_set_title(window, fl_value_get_string(args));
  fl_method_call_respond_success(call, nullptr, nullptr);
}

FlMethodChannel* window_channel_new(FlBinaryMessenger* messenger,
                                    GtkWindow* window) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(messenger, "chemkova/window",
                                                   FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, handle_call, g_object_ref(window), g_object_unref);
  return channel;
}
