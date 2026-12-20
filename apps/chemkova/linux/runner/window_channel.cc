// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "window_channel.h"

#include <cstring>

#include "recording_area.h"

namespace {

struct WindowChannel {
  GtkWindow* window;
  RecordingArea recording_area;
};

void free_channel(gpointer data) {
  auto* channel = static_cast<WindowChannel*>(data);
  g_object_unref(channel->window);
  delete channel;
}

// The size the editor expects the Flutter view to get, as [width, height]
// in logical pixels, which GTK's are.
void respond_size(FlMethodCall* call, int width, int height) {
  g_autoptr(FlValue) size = fl_value_new_list();
  fl_value_append_take(size, fl_value_new_float(width));
  fl_value_append_take(size, fl_value_new_float(height));
  fl_method_call_respond_success(call, size, nullptr);
}

void handle_call(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  auto* self = static_cast<WindowChannel*>(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (strcmp(method, "setTitle") == 0 &&
      fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    gtk_window_set_title(self->window, fl_value_get_string(args));
  } else if (strcmp(method, "fitRecordingArea") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_FLOAT) {
    // The window holds the Flutter view alone.
    GtkWidget* view = gtk_bin_get_child(GTK_BIN(self->window));
    int width;
    int height;
    if (view != nullptr &&
        self->recording_area.Fit(self->window, view, fl_value_get_float(args),
                                 &width, &height)) {
      respond_size(call, width, height);
      return;
    }
  } else if (strcmp(method, "restoreRecordingArea") == 0) {
    GtkWidget* view = gtk_bin_get_child(GTK_BIN(self->window));
    int width;
    int height;
    if (view != nullptr &&
        self->recording_area.Restore(self->window, view, &width, &height)) {
      respond_size(call, width, height);
      return;
    }
  } else if (strcmp(method, "forgetRecordingArea") == 0) {
    self->recording_area.Forget(self->window);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

}  // namespace

FlMethodChannel* window_channel_new(FlBinaryMessenger* messenger,
                                    GtkWindow* window) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(messenger, "chemkova/window",
                                                   FL_METHOD_CODEC(codec));
  auto* self = new WindowChannel{GTK_WINDOW(g_object_ref(window)), {}};
  fl_method_channel_set_method_call_handler(channel, handle_call, self,
                                            free_channel);
  return channel;
}
