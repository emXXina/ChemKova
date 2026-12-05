# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

# Builds ChemKova's Linux release on the oldest distribution it supports.
# A binary linked here runs on Ubuntu 22.04 (glibc 2.35, GLib 2.72) and newer;
# one linked on a newer system can need symbols 22.04 lacks, such as GLib
# 2.80's g_once_init_enter_pointer.
FROM ubuntu:22.04

ARG FLUTTER_VERSION=3.50.0

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        binutils ca-certificates clang cmake curl git libgtk-3-dev \
        liblzma-dev libstdc++-12-dev ninja-build pkg-config unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch "$FLUTTER_VERSION" \
        https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:$PATH"
RUN flutter config --no-analytics --enable-linux-desktop \
    && flutter precache --linux
