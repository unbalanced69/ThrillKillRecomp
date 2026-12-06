/*
 * tk_clean_audio.c - "Clean Audio" mod for Thrill Kill.
 *
 * Fights play CD music and sound effects at once, and the PS1 SPU sums
 * them on a 16-bit bus that saturates before main volume. Measured over a
 * 4-fighter match (work/fight_audio.txt), ~15,000 samples per channel sat at
 * full scale in 1,600+ flat-topped runs: the crackle on hits. This turns on
 * the runtime's output-only enhancement (psx_mod_set_audio_output_enhance):
 * an unsaturated mix with a peak limiter, and optionally cubic instead of
 * Gaussian interpolation for crisper effects. SPU state, capture buffers and
 * reverb stay hardware-exact, so saves and netplay are unaffected. With the
 * feature off the game sounds exactly as the original hardware mix.
 */
#include "mod_plugins.h"

#include <string.h>

#define TK_CA_PACKAGE "tk.enhancement.clean-audio"
#define TK_CA_FEATURE "clean-audio"

static void tk_clean_audio_activate(void) {
    char effects[16] = "";
    if (!psx_mod_option_value(TK_CA_PACKAGE, TK_CA_FEATURE, "effects",
                              effects, sizeof effects) || !effects[0])
        strcpy(effects, "sharper");
    psx_mod_set_audio_output_enhance(1, strcmp(effects, "original") != 0);
}

PSX_MOD_CONSTRUCTOR(tk_register_clean_audio_plugin) {
    (void)psx_mod_register_activation_plugin("tk.clean-audio",
                                             tk_clean_audio_activate);
}
