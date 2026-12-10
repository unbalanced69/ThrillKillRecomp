/*
 * Thrill Kill: "Start in Versus", offline and for netplay hosts.
 *
 * Offline: the launcher's footer checkbox "Start in Versus", beside "Skip
 * launcher on boot" (psx_game_register_launcher_toggle, saved in
 * settings.toml [launcher] title_toggle). Online: the host's checkbox, or
 * "Start in: Versus" in the room's Lobby Settings
 * (psx_game_register_netplay_start_options, disabled for guests); a guest
 * never drives. Either way, when the game boots, player 1's own pad is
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
 * After a match it starts again: once arena selection (mode 0x1D) has been
 * followed by mode 3 for 600 ticks (loading, then the fight), the next title
 * menu (mode 1, selection 2-6) is driven to Versus character select. That is
 * where "No" on the rematch question, or quitting from pause, lands. Backing
 * out of character select or arena selection is not a fight, so the title
 * stays usable for Arcade, Options and the rest.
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
 *   0x801E7024  title selection: 2 Arcade, 3 Versus, 4 Team, 5 Practice,
 *               6 Options (0x801EA94A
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
#define TK_TITLE_FIRST      2u   /* Arcade */
#define TK_TITLE_LAST       6u   /* Options */

#define TK_BTN_START    (1u << 3)
#define TK_BTN_UP       (1u << 4)
#define TK_BTN_DOWN     (1u << 6)
#define TK_BTN_CROSS    (1u << 14)
#define TK_BTN_SQUARE   (1u << 15)

#define TK_PRESS_TICKS  6u
#define TK_WAIT_TICKS   45u   /* after a press starts: delay (up to ~12) + reaction */
#define TK_GIVE_UP_TICKS 7200u /* two minutes after arming: never drive into a match */
#define TK_MODE_ARENA     0x1Du  /* arena selection */
#define TK_FIGHT_TICKS    600u   /* mode-3 ticks after arena selection that count as a fight */

enum { TK_START_TITLE = 0, TK_START_VERSUS = 1 };

static const char *const k_start_labels[] = { "Title screen", "Versus" };

typedef struct TkDriver {
    uint32_t next_tick;
    uint32_t press_end;
    uint32_t last_tick;
    uint32_t armed_tick;   /* when driving (re)started: the give-up clock */
    uint32_t fight_ticks;  /* mode-3 ticks since arena selection */
    uint16_t press;
    int done;              /* at character select: watching, not driving */
    int arena_seen;
    int fought;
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
    if (d->done) {
        /* Watch for a finished match. A fight is arena selection followed by
         * mode 3 (loading, then the fight) for TK_FIGHT_TICKS; backing out to
         * character select clears it. When the title screen shows after a
         * fight ("No" on rematch, or quit from pause), drive to Versus again.
         * Backing out to the title without a fight is left alone. */
        const uint32_t mode = psx_mod_read_word(TK_SCREEN_MODE);
        if (mode == TK_MODE_ARENA) {
            d->arena_seen = 1;
        } else if (mode == TK_MODE_CHAR_SELECT) {
            if (psx_mod_read_word(TK_SCREEN_SUB) == TK_SUB_CHAR_SELECT) {
                d->arena_seen = 0;
                d->fight_ticks = 0;
            } else if (d->arena_seen && ++d->fight_ticks >= TK_FIGHT_TICKS) {
                d->fought = 1;
            }
        } else if (mode == TK_MODE_TITLE && d->fought &&
                   psx_mod_read_byte(TK_TITLE_SELECTION) >= TK_TITLE_FIRST &&
                   psx_mod_read_byte(TK_TITLE_SELECTION) <= TK_TITLE_LAST) {
            d->done = 0;
            d->fought = 0;
            d->arena_seen = 0;
            d->fight_ticks = 0;
            d->armed_tick = tick;
            d->next_tick = tick + TK_WAIT_TICKS;  /* let the title settle */
        }
        return;
    }
    if (tick < d->press_end) {
        *buttons = (uint16_t)(*buttons & ~d->press);
        return;
    }
    if (tick < d->next_tick) return;
    if (tick - d->armed_tick >= TK_GIVE_UP_TICKS) {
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

/* Online only the host (seat 0) drives, when its room says "Start in: Versus"
 * or its launcher checkbox is ticked. A guest never drives, whatever its own
 * checkbox says: its presses would reach the host's game too. */
static void tk_auto_versus_netplay_pad(uint32_t seat, uint32_t tick, uint16_t *buttons) {
    if (seat != 0) return;
    if (psx_game_netplay_start_option() != TK_START_VERSUS && !psx_game_launcher_toggle()) return;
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
        "Versus character select, and return there after each match. Online "
        "this applies when you host (or set the room's Start in to Versus).");
    (void)psx_game_register_offline_local_pad(tk_auto_versus_offline_pad);
}
