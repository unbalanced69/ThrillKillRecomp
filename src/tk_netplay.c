/*
 * Thrill Kill netplay host-profile catalog (vanilla, no gameplay plugin).
 *
 * The runtime refuses every netplay start (launcher LAN / Direct IP rooms and
 * --netplay) until the title registers which simulation setups it has
 * qualified: "This title has no qualified host simulation catalog." This is
 * Thrill Kill's policy, a trusted local declaration that is never accepted
 * from a peer.
 *
 * Qualified setup, revision 1: x86-64 Windows builds of this repository
 * (native GAME.EXE overlay cache, bundled OpenBIOS), either execution backend.
 * Evidence: two peers over loopback run the same match frame-identically
 * (work/NOTES.md, "Netplay"). Raise the revision, and the qualification
 * digest with it, whenever that evidence is redone for a changed setup.
 *
 * Every peer must still run the same build: the host profile carries the
 * executable's SHA-256, so different builds never share a match.
 */
#include "mod_netplay.h"
#include "mod_plugins.h"
#include "netplay_host_catalog.h"

#include <string.h>

/* SHA-256 of "ThrillKillRecomp SLUS-00752 netplay qualification r1: x64,
 * native GAME.EXE cache, OpenBIOS, loopback 2-peer determinism". */
static const uint8_t k_tk_qualification_r1[32] = {
    0x6f, 0x5a, 0x5a, 0xad, 0x02, 0xc1, 0x48, 0xe6, 0x9d, 0x67, 0xa5, 0xc9,
    0x57, 0x38, 0x50, 0xce, 0x41, 0x0b, 0x30, 0x06, 0xa8, 0x54, 0x0b, 0xec,
    0x50, 0x66, 0x80, 0x78, 0xe9, 0x41, 0xa8, 0xf3,
};

static PSXHostProfileRule s_tk_rules[1];

static int tk_netplay_host_profiles(const PSXModNetplayHostStartup *in,
                                    PSXHostProfileCatalog *out) {
    PSXHostProfileRule *r = &s_tk_rules[0];
    (void)in;
    if (!out) return 0;
    if (!r->revision) {
        memset(r, 0, sizeof *r);
        strcpy(r->profile, "thrillkill-x64");
        r->revision = 1;
        r->flags = PSX_HOST_PROFILE_OBSERVER;   /* spectators may watch */
        memcpy(r->qualification, k_tk_qualification_r1, sizeof r->qualification);
        r->implementation_count = 2;
        r->implementations[0].backend = PSX_HOST_BACKEND_ENHANCED;
        r->implementations[0].architectures = 1u << PSX_HOST_ARCH_X64;
        r->implementations[0].required_features = PSX_HOST_SSE2;
        r->implementations[1].backend = PSX_HOST_BACKEND_REFERENCE;
        r->implementations[1].architectures = 1u << PSX_HOST_ARCH_X64;
        r->implementations[1].required_features = PSX_HOST_SSE2;
    }
    out->rules = s_tk_rules;
    out->count = 1;
    return 1;
}

PSX_MOD_CONSTRUCTOR(tk_register_netplay_catalog) {
    (void)psx_mod_register_vanilla_host_profiles(tk_netplay_host_profiles);
    /* New rooms start in delay-sync. Netplay runs GAME.EXE on the
     * interpreter, so a rollback is a joint pause of both PCs while up to
     * ~24 frames replay, and rollback auto-delay also retunes D during the
     * first minute: both read as jitter. Delay-sync holds one input delay
     * sized from the measured RTT and never replays (see AGENTS.md,
     * "Netplay smoothness"). Rollback stays one checkbox away. */
    psx_mod_netplay_set_default_rollback(0);
}
