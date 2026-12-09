/*
 * Thrill Kill: "Start in Versus", offline and for netplay hosts.
 *
 * Offline: the launcher's footer checkbox "Start in Versus", beside "Skip
 * launcher on boot" (psx_game_register_launcher_toggle, saved in
 * settings.toml [launcher] title_toggle). Online: the host picks "Start in:
 * Versus" in the room's Lobby Settings (psx_game_register_netplay_start_options,
 * disabled for guests). Either way, when the game boots, player 1's own pad is
 * pressed through the boot screens to Versus character select:
 *
 *   warning / intro FMV (mode 0)    CROSS+SQUARE+START (agree, skip)
 *   memory-card screen (mode 7)     CROSS (continue)
 *   blank card: "Game Data Not     CROSS (continue)
 *     Found" (mode 2)
 *   title menu (mode 1)             DOWN/UP until Versus is shown, then CROSS
 *   character select (mode 3, 2)    done; nothing more is pressed
 *   anything else (loading, fades)  wait
 *
 * Offline the presses go onto P1's pad each frame
 * (psx_game_register_offline_local_pad). Online only the host's local pad
 * changes (psx_game_register_netplay_local_pad), before it is sent: every
 * peer receives and simulates that pad like any other input, so both PCs stay
 * in step and nothing else is synchronised. Presses are ORed onto the real
 * pad, so the player can still press buttons.
 *
 * Decisions read the screen from RAM, not the clock, because the
 * memory-card screen differs between cards. Each press is held a few ticks,
 * then the driver waits long enough for input delay and the game to react
 * before it looks again. RAM (SLUS_007.52 globals, checked live):
 *   0x801E6D24  screen mode: 0 boot, 7 memory card, 1 title, 3 character
 *               select, others in between (13, and 3 while loading)
 *   0x801E6D28  second word: 2 at character select (3 while loading)
 *   0x801E7024  title selection: 2 Arcade, 3 Versus, 4 Team (0x801EA94A
 *               holds the same index one press late, so it is not used)
 * PSX_NETPLAY_START_OPTION=1 picks it on the host of a --netplay
 * command-line session.
 */
#include "mod_plugins.h"

#include <stdint.h>

#define TK_SCREEN_MODE      0x801E6D24u
#define TK_TITLE_SELECTION  0x801E7024u
#define TK_SCREEN_SUB       0x801E6D28u
#define TK_SUB_CHAR_SELECT  2u
#define TK_MODE_BOOT        0u
#define TK_MODE_TITLE       1u
#define TK_MODE_LOAD_DATA   2u
#define TK_MODE_CHAR_SELECT 3u
#define TK_MODE_MEMCARD     7u
#define TK_TITLE_VERSUS     3u

#define TK_BTN_START    (1u << 3)
#define TK_BTN_UP       (1u << 4)
#define TK_BTN_DOWN     (1u << 6)
#define TK_BTN_CROSS    (1u << 14)
#define TK_BTN_SQUARE   (1u << 15)

#define TK_PRESS_TICKS  6u
#define TK_WAIT_TICKS   45u   /* after a press starts: delay (up to ~12) + reaction */
#define TK_GIVE_UP_TICK 7200u /* two minutes: never drive a match past boot */

enum { TK_START_TITLE = 0, TK_START_VERSUS = 1 };

static const char *const k_start_labels[] = { "Title screen", "Versus" };

typedef struct TkDriver {
    uint32_t next_tick;
    uint32_t press_end;
    uint32_t last_tick;
    uint16_t press;
    int done;
} TkDriver;

static TkDriver s_net;
static TkDriver s_offline;

/* One frame of the boot-screen driver: ORs the current press onto *buttons. */
static void tk_drive(TkDriver *d, uint32_t tick, uint16_t *buttons) {
    if (tick < d->last_tick) {   /* a new session: start over */
        TkDriver fresh = {0};
        *d = fresh;
    }
    d->last_tick = tick;
    if (d->done) return;
    if (tick < d->press_end) {
        *buttons = (uint16_t)(*buttons & ~d->press);
        return;
    }
    if (tick < d->next_tick) return;
    if (tick >= TK_GIVE_UP_TICK) {
        d->done = 1;
        return;
    }
    uint16_t press;
    const uint32_t mode = psx_mod_read_word(TK_SCREEN_MODE);
    switch (mode) {
    case TK_MODE_CHAR_SELECT:
        if (psx_mod_read_word(TK_SCREEN_SUB) == TK_SUB_CHAR_SELECT) {
            d->done = 1;
            return;
        }
        return;   /* mode 3 also shows while the game loads */
    case TK_MODE_TITLE: {
        const uint8_t sel = psx_mod_read_byte(TK_TITLE_SELECTION);
        press = sel == TK_TITLE_VERSUS ? TK_BTN_CROSS
              : sel < TK_TITLE_VERSUS  ? TK_BTN_DOWN : TK_BTN_UP;
        break;
    }
    case TK_MODE_LOAD_DATA:   /* blank card: "Game Data Not Found, X Continue" */
    case TK_MODE_MEMCARD:
        press = TK_BTN_CROSS;
        break;
    case TK_MODE_BOOT:
        press = TK_BTN_CROSS | TK_BTN_SQUARE | TK_BTN_START;
        break;
    default:
        return;   /* loading or a fade: wait */
    }
    d->press = press;
    d->press_end = tick + TK_PRESS_TICKS;
    d->next_tick = tick + TK_WAIT_TICKS;
    *buttons = (uint16_t)(*buttons & ~press);
}

static void tk_auto_versus_netplay_pad(uint32_t seat, uint32_t tick, uint16_t *buttons) {
    (void)seat;
    if (psx_game_netplay_start_option() != TK_START_VERSUS) return;
    tk_drive(&s_net, tick, buttons);
}

static void tk_auto_versus_offline_pad(uint32_t seat, uint32_t tick, uint16_t *buttons) {
    if (seat != 0 || !psx_game_launcher_toggle()) return;
    tk_drive(&s_offline, tick, buttons);
}

PSX_MOD_CONSTRUCTOR(tk_register_auto_versus) {
    (void)psx_game_register_netplay_start_options("Start in", k_start_labels, 2);
    (void)psx_game_register_netplay_local_pad(tk_auto_versus_netplay_pad);
    (void)psx_game_register_launcher_toggle(
        "Start in Versus",
        "Skip the warning, intro, memory-card screen and title menu and open on "
        "Versus character select. Online, the host's room setting decides.");
    (void)psx_game_register_offline_local_pad(tk_auto_versus_offline_pad);
}
