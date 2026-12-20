// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "window_size.h"

namespace {

constexpr char kGroup[] = "Window";
constexpr char kData[] = "chemkova-window-size";

struct WindowSize {
  int width;
  int height;
  gboolean maximized;
  // While the window has a recording's shape, the size from before it is
  // kept rather than the shape's.
  gboolean held;
};

gchar* folder_path() {
  return g_build_filename(g_get_user_state_dir(), "chemkova", nullptr);
}

gchar* file_path() {
  g_autofree gchar* folder = folder_path();
  return g_build_filename(folder, "window.ini", nullptr);
}

void save(const WindowSize* size) {
  if (size->width <= 0 || size->height <= 0) {
    return;
  }
  g_autofree gchar* folder = folder_path();
  if (g_mkdir_with_parents(folder, 0700) != 0) {
    return;
  }
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_key_file_set_integer(file, kGroup, "width", size->width);
  g_key_file_set_integer(file, kGroup, "height", size->height);
  g_key_file_set_boolean(file, kGroup, "maximized", size->maximized);
  g_autofree gchar* path = file_path();
  g_key_file_save_to_file(file, path, nullptr);
}

// Maximized, full-screen and tiled sizes are the desktop's, so only the size
// the user chose is kept, to come back to after un-maximizing.
void on_size_allocate(GtkWidget* widget, GdkRectangle*, gpointer user_data) {
  GdkWindow* gdk_window = gtk_widget_get_window(widget);
  if (gdk_window != nullptr &&
      (gdk_window_get_state(gdk_window) &
       (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
        GDK_WINDOW_STATE_TILED)) != 0) {
    return;
  }
  auto* size = static_cast<WindowSize*>(user_data);
  if (size->held) return;
  gtk_window_get_size(GTK_WINDOW(widget), &size->width, &size->height);
}

gboolean on_window_state(GtkWidget*, GdkEventWindowState* event,
                         gpointer user_data) {
  auto* size = static_cast<WindowSize*>(user_data);
  if (size->held) return FALSE;
  size->maximized =
      (event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
  return FALSE;
}

void set_held(GtkWindow* window, gboolean held) {
  auto* size =
      static_cast<WindowSize*>(g_object_get_data(G_OBJECT(window), kData));
  if (size == nullptr) return;
  size->held = held;
  if (held) return;
  // The size it has now, as the size-allocate that follows may not come
  // when it doesn't change.
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_window != nullptr &&
      (gdk_window_get_state(gdk_window) &
       (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
        GDK_WINDOW_STATE_TILED)) == 0) {
    gtk_window_get_size(window, &size->width, &size->height);
  }
}

// Saved when closing is asked for, as the window is still whole then, and
// again once it's gone, in case it was closed another way.
gboolean on_delete(GtkWidget*, GdkEvent*, gpointer user_data) {
  save(static_cast<WindowSize*>(user_data));
  return FALSE;
}

void on_destroy(GtkWidget*, gpointer user_data) {
  save(static_cast<WindowSize*>(user_data));
}

void free_size(gpointer data, GClosure*) { g_free(data); }

}  // namespace

void window_size_hold(GtkWindow* window) { set_held(window, TRUE); }

void window_size_release(GtkWindow* window) { set_held(window, FALSE); }

void window_size_restore_and_keep(GtkWindow* window) {
  auto* size = g_new0(WindowSize, 1);
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_autofree gchar* path = file_path();
  if (g_key_file_load_from_file(file, path, G_KEY_FILE_NONE, nullptr)) {
    int width = g_key_file_get_integer(file, kGroup, "width", nullptr);
    int height = g_key_file_get_integer(file, kGroup, "height", nullptr);
    if (width > 0 && height > 0) {
      size->width = width;
      size->height = height;
      gtk_window_set_default_size(window, width, height);
    }
    if (g_key_file_get_boolean(file, kGroup, "maximized", nullptr)) {
      size->maximized = TRUE;
      gtk_window_maximize(window);
    }
  }
  g_object_set_data(G_OBJECT(window), kData, size);
  g_signal_connect(window, "size-allocate", G_CALLBACK(on_size_allocate),
                   size);
  g_signal_connect(window, "window-state-event", G_CALLBACK(on_window_state),
                   size);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_delete), size);
  g_signal_connect_data(window, "destroy", G_CALLBACK(on_destroy), size,
                        free_size, static_cast<GConnectFlags>(0));
}
