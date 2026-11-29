// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "clipboard_channel.h"

#include <gtk/gtk.h>

#include <cstring>

namespace {

// Every ChemKova window offers the same name, so they can paste each other's
// drawings. It's the Linux counterpart of the Windows runner's "ChemKova
// Drawing" format.
constexpr char kDrawingTarget[] = "application/x-chemkova-drawing";

enum Target : guint { kPng, kSvg, kDrawing };

// What's on the clipboard while ChemKova owns it. GTK hands the bytes out
// when another program asks, so they're kept until something else is copied.
struct Copied {
  GBytes* png;
  GBytes* svg;
  GBytes* drawing;
};

GtkClipboard* clipboard() {
  return gtk_clipboard_get_for_display(gdk_display_get_default(),
                                       GDK_SELECTION_CLIPBOARD);
}

void give(GtkClipboard*, GtkSelectionData* selection, guint target,
          gpointer user_data) {
  auto* copied = static_cast<Copied*>(user_data);
  GBytes* bytes = target == kPng   ? copied->png
                  : target == kSvg ? copied->svg
                                   : copied->drawing;
  if (bytes == nullptr) {
    return;
  }
  gsize size;
  const auto* data = static_cast<const guchar*>(g_bytes_get_data(bytes, &size));
  gtk_selection_data_set(selection, gtk_selection_data_get_target(selection), 8,
                         data, static_cast<gint>(size));
}

void forget(GtkClipboard*, gpointer user_data) {
  auto* copied = static_cast<Copied*>(user_data);
  g_clear_pointer(&copied->png, g_bytes_unref);
  g_clear_pointer(&copied->svg, g_bytes_unref);
  g_clear_pointer(&copied->drawing, g_bytes_unref);
  g_free(copied);
}

GBytes* bytes_of(FlValue* arguments, const char* key) {
  FlValue* value = fl_value_lookup_string(arguments, key);
  if (value == nullptr) {
    return nullptr;
  }
  switch (fl_value_get_type(value)) {
    case FL_VALUE_TYPE_UINT8_LIST:
      return g_bytes_new(fl_value_get_uint8_list(value),
                         fl_value_get_length(value));
    case FL_VALUE_TYPE_STRING: {
      const gchar* text = fl_value_get_string(value);
      return g_bytes_new(text, strlen(text));
    }
    default:
      return nullptr;
  }
}

void copy_image(FlMethodCall* call) {
  FlValue* arguments = fl_method_call_get_args(call);
  if (fl_value_get_type(arguments) != FL_VALUE_TYPE_MAP) {
    fl_method_call_respond_error(call, "bad_arguments", "The image is missing.",
                                 nullptr, nullptr);
    return;
  }
  auto* copied = g_new0(Copied, 1);
  copied->png = bytes_of(arguments, "png");
  copied->svg = bytes_of(arguments, "svg");
  copied->drawing = bytes_of(arguments, "drawing");
  if (copied->png == nullptr || copied->svg == nullptr) {
    forget(nullptr, copied);
    fl_method_call_respond_error(call, "bad_arguments", "The image is missing.",
                                 nullptr, nullptr);
    return;
  }
  const GtkTargetEntry targets[] = {
      {const_cast<gchar*>(kDrawingTarget), 0, kDrawing},
      {const_cast<gchar*>("image/svg+xml"), 0, kSvg},
      {const_cast<gchar*>("image/png"), 0, kPng},
  };
  // The drawing's target comes first and is left out without a drawing.
  const GtkTargetEntry* offered = copied->drawing ? targets : targets + 1;
  guint count = copied->drawing ? 3 : 2;
  if (!gtk_clipboard_set_with_data(clipboard(), offered, count, give, forget,
                                   copied)) {
    forget(nullptr, copied);
    fl_method_call_respond_error(call, "clipboard",
                                 "The system's clipboard refused the image.",
                                 nullptr, nullptr);
    return;
  }
  // Lets a clipboard manager keep it after ChemKova closes.
  gtk_clipboard_set_can_store(clipboard(), offered, count);
  fl_method_call_respond_success(call, nullptr, nullptr);
}

void on_drawing_received(GtkClipboard*, GtkSelectionData* selection,
                         gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  gint length = gtk_selection_data_get_length(selection);
  if (length < 0) {
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  g_autofree gchar* text = g_strndup(
      reinterpret_cast<const gchar*>(gtk_selection_data_get_data(selection)),
      length);
  g_autoptr(FlValue) result = fl_value_new_string(text);
  fl_method_call_respond_success(call, result, nullptr);
}

void handle_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  if (strcmp(method, "copyImage") == 0) {
    copy_image(call);
  } else if (strcmp(method, "readDrawing") == 0) {
    // Asked for without waiting, as another program may take a moment to
    // answer, and the answer goes back once it comes.
    gtk_clipboard_request_contents(
        clipboard(), gdk_atom_intern_static_string(kDrawingTarget),
        on_drawing_received, g_object_ref(call));
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

}  // namespace

FlMethodChannel* clipboard_channel_new(FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      messenger, "chemkova/clipboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, handle_call, nullptr,
                                            nullptr);
  return channel;
}
