/*
 * A7800SettingsWindow -- see SettingsWindow.h.
 *
 * Same keys and defaults as the other frontends' Preferences, so a machine
 * configured in one comes up the same in another. The TV system and the BIOS
 * take effect at once (a new console); the controllers, the analog stick, the
 * High Score Cart, the picture and the volume apply at once too; audio,
 * gamepads and FujiNet on or off restart the session when the window closes.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "SettingsWindow.h"

#import "help/HelpWindow.h"

FUJI_SETTINGS_STORE(store, a7800session);
FUJI_SETTINGS_PADS(pads, a7800session);

static NSString *const kPortKeys[2] = { @"port0_type", @"port1_type" };

@implementation A7800SettingsWindow {
    a7800session *_session;
    NSPopUpButton *_bios[2];        /* the NTSC console's, the PAL console's */
    NSPopUpButton *_ports[2];
    NSButton *_scores;
}

+ (NSArray<NSString *> *)paneNames
{
    return @[ @"Machine", @"Display", @"Audio", @"Input", @"FujiNet" ];
}

- (instancetype)initWithSession:(a7800session *)session
{
    self = [super initWithSession:session store:&store pads:&pads];
    if (!self) return nil;
    _session = session;
    return self;
}

- (NSButton *)helpButton { return A7800HelpButton(nil); }
- (void)setHelpContext:(NSString *)context { A7800SetHelpContext(self.window, context); }

- (void)set:(NSString *)key value:(int)value
{
    if ([key isEqual:@"region"]) {
        a7800session_set_region(_session, value);
        if (_onMachine) _onMachine();
    } else if ([key isEqual:@"hsc"]) {
        a7800session_set_hsc(_session, value);
    } else if ([key isEqual:kPortKeys[0]] || [key isEqual:kPortKeys[1]]) {
        a7800session_set_port_type(_session, [key isEqual:kPortKeys[1]], value);
        if (self.onInput) self.onInput();
    } else if ([key isEqual:@"analog_joystick"]) {
        a7800session_set_analog(_session, value);
    } else if ([key isEqual:@"volume"]) {
        a7800session_set_volume(_session, value);
    } else {
        [super set:key value:value];
    }
}

/* The default keys and gamepad buttons, and every gamepad back on Automatic. */
- (void)resetBindings
{
    a7800session_bindings_reset(_session);
    for (int i = 0; i < a7800session_gamepad_count(_session); i++)
        a7800session_gamepad_assign(_session, i, -1);
}

/* ---- Machine ------------------------------------------------------------- */

/* A console's BIOS: None, or one of MAME's for that console, each usable once
 * imported. The item tags are the session's BIOS indices. */
- (void)fillBios:(NSPopUpButton *)popup region:(int)region
{
    [popup removeAllItems];
    [popup addItemWithTitle:@"None (the cartridge starts directly)"];
    popup.lastItem.tag = -1;
    for (int i = 0; i < a7800session_bios_count(); i++) {
        const a7800_bios_info *info = a7800session_bios_info(i);
        if (!info || info->region != region) continue;
        const BOOL have = a7800session_bios_available(_session, i) != 0;
        [popup addItemWithTitle:have ? @(info->desc)
                                     : [NSString stringWithFormat:@"%s (not imported)", info->desc]];
        popup.lastItem.tag = i;
        popup.lastItem.enabled = have;
    }
    if (![popup selectItemWithTag:a7800session_bios(_session, region)]) [popup selectItemAtIndex:0];
    popup.toolTip = popup.titleOfSelectedItem;       /* the long names are cut off */
}

- (void)biosChanged:(NSPopUpButton *)sender
{
    a7800session_set_bios(_session, sender == _bios[1] ? A7800_REGION_PAL : A7800_REGION_NTSC,
                          (int)sender.selectedItem.tag);
    sender.toolTip = sender.titleOfSelectedItem;
    if (_onMachine) _onMachine();
}

- (void)refreshMachine
{
    if (!self.built) return;
    [self fillBios:_bios[0] region:A7800_REGION_NTSC];
    [self fillBios:_bios[1] region:A7800_REGION_PAL];
    _scores.enabled = a7800session_hsc_available(_session) != 0;
    _scores.state = a7800session_hsc(_session) ? NSControlStateValueOn : NSControlStateValueOff;
    [self refreshPorts];
}

- (NSView *)buildMachinePane
{
    FujiSettingsForm *form = [self form];
    [form addLabel:@"TV system" control:[self popUp:FujiSettingsNames(a7800_region_name)
                                                key:@"region" fallback:A7800_REGION_AUTO]];
    [form beginGroup];
    for (int i = 0; i < 2; i++) {
        _bios[i] = FujiSettingsPopUp(@[], 0, self, @selector(biosChanged:));
        _bios[i].autoenablesItems = NO;      /* what is not imported stays grey */
        [form addLabel:i ? @"PAL BIOS" : @"NTSC BIOS" control:_bios[i]];
    }
    [form addNote:@"No BIOS is needed. Machine \u25b8 Import BIOS\u2026 adds your own."];
    [form beginGroup];
    [form addNote:@"The TV system and the BIOS take effect at once: a new console."];

    [form beginGroup];
    _scores = [self box:@"High Score Cart" key:@"hsc" fallback:0];
    [form addLabel:nil control:_scores];
    [form addNote:@"Games keep their high scores. It needs its ROM: import it the same way."];
    return form;
}

/* ---- Input --------------------------------------------------------------- */

/* Auto says what it resolved to for the running game. */
- (void)refreshPorts
{
    for (int port = 0; port < 2; port++) {
        const char *now = a7800_ctrl_type_name(a7800session_port_detected(_session, port));
        NSString *title = [NSString stringWithFormat:@"Auto (now: %s)", now ? now : "?"];
        NSMenuItem *item = [_ports[port] itemAtIndex:A7800_CTRL_AUTO];
        if (![item.title isEqual:title]) item.title = title;
        const int type = a7800session_port_type(_session, port);
        if (_ports[port].indexOfSelectedItem != type) [_ports[port] selectItemAtIndex:type];
    }
}

- (NSView *)buildInputPane
{
    FujiSettingsForm *form = [self form];
    for (int port = 0; port < 2; port++) {
        _ports[port] = [self popUp:FujiSettingsNames(a7800_ctrl_type_name) key:kPortKeys[port]
                          fallback:A7800_CTRL_AUTO];
        [form addLabel:port ? @"Player 2" : @"Player 1" control:_ports[port]];
    }
    [form beginGroup];
    [self addPads:@[ @"Automatic", @"Player 1", @"Player 2" ] label:@"Plays as" into:form];
    [form addLabel:nil control:[self box:@"Analog sticks drive the joystick" key:@"analog_joystick"
                                fallback:1]];
    [form addNote:@"These apply at once."];
    [form beginGroup];
    [form addLabel:nil control:[self box:@"Enable gamepads" key:@"enable_gamepad" fallback:1]];
    [form addNote:@"Restarts the session when this window closes."];
    [form beginGroup];
    [self addControlsInto:form];
    return form;
}

/* ---- the others ---------------------------------------------------------- */

- (NSView *)buildDisplayPane
{
    FujiSettingsForm *form = [self form];
    [self addAspects:@[ @"4:3 TV", @"Square pixels" ] key:@"aspect" smooth:@"smooth" into:form];
    [form addNote:@"These apply at once. They are in the View menu too."];
    return form;
}

- (NSView *)buildPane:(NSString *)name
{
    if ([name isEqual:@"Machine"]) return [self buildMachinePane];
    if ([name isEqual:@"Display"]) return [self buildDisplayPane];
    if ([name isEqual:@"Audio"]) return [self audioPaneWithVolume:YES];
    if ([name isEqual:@"Input"]) return [self buildInputPane];
    return [self fujiNetPane:@"127.0.0.1:11510"];
}

- (void)panesBuilt
{
    [super panesBuilt];
    [self refreshMachine];
}

- (void)tick
{
    [super tick];
    [self refreshPorts];
}
@end
