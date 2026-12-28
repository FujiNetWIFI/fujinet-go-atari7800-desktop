/*
 * A7800SettingsWindow -- the Settings window: Machine, Display, Audio, Input and FujiNet.
 * See SettingsWindow.m, and settings/ for what every machine shares.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#pragma once

#import "settings/SettingsPanes.h"

#include "a7800session.h"

@interface A7800SettingsWindow : FujiSettingsPanes
- (instancetype)initWithSession:(a7800session *)session;

/* The TV system or the BIOS changed: there is a new console. */
@property (nonatomic, copy) void (^onMachine)(void);

/* An import, or the Controllers window, changed what is shown. */
- (void)refreshMachine;
@end
