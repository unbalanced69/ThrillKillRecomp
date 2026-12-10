/*
 * Thrill Kill "Unlock everything" cheat.
 *
 * Backs the "tk.cheat.unlock-all" package
 * (mods/preloaded/packages/tk.cheat.unlock-all). While the feature is on, every
 * VBlank ORs the unlock bits into the game's progress record, which the boot
 * program keeps at the end of its image (this disc is the "Final Beta" build;
 * the same halfwords the published Final Beta cheat codes write):
 *
 *   0x801E6DFE  fighters  bits 0-7 the starting eight, bits 8-10 the hidden
 *                         Marukka, Judas and Cain          -> 0x07FF
 *   0x801E6E00  arenas    one bit per arena                 -> 0xFFFF
 *   0x801E6E02  endings   one bit per ending movie          -> 0xFFFF
 *
 * Bits are only ever added, never cleared. Nothing is written until the game
 * has set up its default roster (the starting eight fighters present), so the
 * record is never touched while it holds boot-time garbage. The game saves
 * this record to the memory card with its options: unlocks earned this way
 * stay in that save after the cheat is turned off.
 */
#include "mod_plugins.h"

#include <stdint.h>

#define TK_PROGRESS_FIGHTERS 0x801E6DFEu
#define TK_PROGRESS_ARENAS   0x801E6E00u
#define TK_PROGRESS_ENDINGS  0x801E6E02u

#define TK_ALL_FIGHTERS 0x07FFu
#define TK_ALL_ARENAS   0xFFFFu
#define TK_ALL_ENDINGS  0xFFFFu
#define TK_BASE_ROSTER  0x00FFu

static void tk_or_half(uint32_t address, uint16_t bits) {
    const uint16_t now = psx_mod_read_half(address);
    if ((uint16_t)(now | bits) != now)
        psx_mod_write_half(address, (uint16_t)(now | bits));
}

static void tk_unlock_all_vblank(void) {
    if ((psx_mod_read_half(TK_PROGRESS_FIGHTERS) & TK_BASE_ROSTER) != TK_BASE_ROSTER)
        return;   /* progress record not set up yet */
    tk_or_half(TK_PROGRESS_FIGHTERS, TK_ALL_FIGHTERS);
    tk_or_half(TK_PROGRESS_ARENAS, TK_ALL_ARENAS);
    tk_or_half(TK_PROGRESS_ENDINGS, TK_ALL_ENDINGS);
}

PSX_MOD_CONSTRUCTOR(tk_register_unlock_all_plugin) {
    /* Offline: only when the player enables the Unlock Everything mod. */
    (void)psx_mod_register_vblank_plugin("tk.unlock-all", tk_unlock_all_vblank);
    /* Online: every match, for both players. Netplay clears the mod plan, so
     * this is a game-owned hook; it runs on guest VBlank on both peers at the
     * same instant, keeping the simulations identical. */
    (void)psx_game_register_netplay_vblank(tk_unlock_all_vblank);
    (void)psx_game_register_netplay_lobby_note(
        "Unlock Everything is on automatically for online matches: all 11 "
        "fighters and every arena are open to both players.");
}
