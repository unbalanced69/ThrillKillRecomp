/*
 * Thrill Kill: host option "Start in Versus" for netplay rooms.
 *
 * The host picks "Start in: Versus" in the launcher room (the framework's
 * psx_game_register_netplay_start_options, shown as the room's session
 * selector, disabled for guests). When the match boots, the host's own pad is
 * pressed for it through the boot screens to Versus character select:
 *
 *   warning / intro FMV (mode 0)    CROSS+SQUARE+START (agree, skip)
 *   memory-card screen (mode 7)     CROSS (continue)
 *   title menu (mode 1)             DOWN/UP until Versus is shown, then CROSS
 *   character select (mode 3, 2)    done; nothing more is pressed
 *   anything else (loading, fades)  wait
 *
 * Only the host's local pad changes (psx_game_register_netplay_local_pad),
 * before it is sent. Every peer receives and simulates that pad like any
 * other input, so both PCs stay in step and nothing else is synchronised.
 * Presses are ORed onto the host's real pad, so the host can still play.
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
 * Offline this never runs. PSX_NETPLAY_START_OPTION=1 picks it on the host
 * of a --netplay command-line session.
 */
#include "mod_plugins.h"

#include <stdint.h>

#define TK_SCREEN_MODE      0x801E6D24u
#define TK_TITLE_SELECTION  0x801E7024u
#define TK_SCREEN_SUB       0x801E6D28u
#define TK_SUB_CHAR_SELECT  2u
#define TK_MODE_BOOT        0u
#define TK_MODE_TITLE       1u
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

static uint32_t s_next_tick;
static uint32_t s_press_end;
static uint16_t s_press;
static int s_done;

static void tk_auto_versus_pad(uint32_t seat, uint32_t tick, uint16_t *buttons) {
    (void)seat;
    if (s_done) return;
    if (psx_game_netplay_start_option() != TK_START_VERSUS) {
        s_done = 1;
        return;
    }
    if (tick < s_press_end) {
        *buttons = (uint16_t)(*buttons & ~s_press);
        return;
    }
    if (tick < s_next_tick) return;
    if (tick >= TK_GIVE_UP_TICK) {
        s_done = 1;
        return;
    }
    uint16_t press;
    const uint32_t mode = psx_mod_read_word(TK_SCREEN_MODE);
    switch (mode) {
    case TK_MODE_CHAR_SELECT:
        if (psx_mod_read_word(TK_SCREEN_SUB) == TK_SUB_CHAR_SELECT) {
            s_done = 1;
            return;
        }
        return;   /* mode 3 also shows while the game loads */
    case TK_MODE_TITLE: {
        const uint8_t sel = psx_mod_read_byte(TK_TITLE_SELECTION);
        press = sel == TK_TITLE_VERSUS ? TK_BTN_CROSS
              : sel < TK_TITLE_VERSUS  ? TK_BTN_DOWN : TK_BTN_UP;
        break;
    }
    case TK_MODE_MEMCARD:
        press = TK_BTN_CROSS;
        break;
    case TK_MODE_BOOT:
        press = TK_BTN_CROSS | TK_BTN_SQUARE | TK_BTN_START;
        break;
    default:
        return;   /* loading or a fade: wait */
    }
    s_press = press;
    s_press_end = tick + TK_PRESS_TICKS;
    s_next_tick = tick + TK_WAIT_TICKS;
    *buttons = (uint16_t)(*buttons & ~s_press);
}

PSX_MOD_CONSTRUCTOR(tk_register_auto_versus) {
    (void)psx_game_register_netplay_start_options("Start in", k_start_labels, 2);
    (void)psx_game_register_netplay_local_pad(tk_auto_versus_pad);
}
