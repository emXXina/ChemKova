// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "recording_area.h"

#include <algorithm>
#include <cmath>

#include "window_size.h"

namespace {

bool is_maximized(GtkWindow* window) {
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  return gdk_window != nullptr &&
         (gdk_window_get_state(gdk_window) &
          (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
           GDK_WINDOW_STATE_TILED)) != 0;
}

// What the window has around |content|, such as a title bar GTK draws
// itself.
void inner_frame(GtkWindow* window, GtkWidget* content, int* width,
                 int* height) {
  int window_width;
  int window_height;
  gtk_window_get_size(window, &window_width, &window_height);
  GtkAllocation view;
  gtk_widget_get_allocation(content, &view);
  *width = std::max(0, window_width - view.width);
  *height = std::max(0, window_height - view.height);
}

}  // namespace

bool RecordingArea::Fit(GtkWindow* window, GtkWidget* content, double aspect,
                        int* fitted_width, int* fitted_height) {
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (aspect <= 0 || gdk_window == nullptr) return false;
  if (!saved_) {
    saved_ = true;
    maximized_ = is_maximized(window);
    gtk_window_get_position(window, &x_, &y_);
    gtk_window_get_size(window, &width_, &height_);
    // Closing in the shape keeps the size from before it.
    window_size_hold(window);
  }
  if (is_maximized(window)) gtk_window_unmaximize(window);

  GdkDisplay* display = gdk_window_get_display(gdk_window);
  GdkMonitor* monitor = gdk_display_get_monitor_at_window(display, gdk_window);
  if (monitor == nullptr) return false;
  GdkRectangle work;
  gdk_monitor_get_workarea(monitor, &work);

  // What the window has around the view: a title bar GTK draws itself, and
  // the desktop's frame around the window, which only X11 tells.
  int inner_width;
  int inner_height;
  inner_frame(window, content, &inner_width, &inner_height);
  GdkRectangle frame;
  gdk_window_get_frame_extents(gdk_window, &frame);
  const int outer_width =
      std::max(0, frame.width - gdk_window_get_width(gdk_window));
  const int outer_height =
      std::max(0, frame.height - gdk_window_get_height(gdk_window));

  const int room_width = work.width - outer_width - inner_width;
  const int room_height = work.height - outer_height - inner_height;
  if (room_width <= 0 || room_height <= 0) return false;
  int width = room_width;
  int height = static_cast<int>(std::lround(width / aspect));
  if (height > room_height) {
    height = room_height;
    width = std::min(room_width, static_cast<int>(std::lround(height * aspect)));
  }

  gtk_window_resize(window, width + inner_width, height + inner_height);
  // Wayland doesn't let apps place their windows, so there the desktop
  // decides where it goes.
  gtk_window_move(
      window, work.x + (work.width - width - inner_width - outer_width) / 2,
      work.y);
  *fitted_width = width;
  *fitted_height = height;
  return true;
}

bool RecordingArea::Restore(GtkWindow* window, GtkWidget* content,
                            int* restored_width, int* restored_height) {
  int inner_width;
  int inner_height;
  inner_frame(window, content, &inner_width, &inner_height);
  if (!saved_) {
    GtkAllocation view;
    gtk_widget_get_allocation(content, &view);
    *restored_width = view.width;
    *restored_height = view.height;
    return true;
  }
  saved_ = false;
  gtk_window_resize(window, width_, height_);
  gtk_window_move(window, x_, y_);
  if (maximized_) gtk_window_maximize(window);
  window_size_release(window);
  if (maximized_) return false;
  *restored_width = width_ - inner_width;
  *restored_height = height_ - inner_height;
  return true;
}

void RecordingArea::Forget(GtkWindow* window) {
  if (!saved_) return;
  saved_ = false;
  window_size_release(window);
}
