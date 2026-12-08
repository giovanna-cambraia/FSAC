/* ===========================================================================
 * File    : software/integration/tests/fsac_integration_gw_helpers.c
 * Purpose : C side of the gateway isolation test (host only)
 *
 * The Ada test (test_gateway_isolation.adb) calls these functions. They drive
 * the REAL mission gateway (fsac_gw_1553.c) with hostile traffic: every
 * rejection type, accepted receives, transmit requests, a flood that trips the
 * rate limit, and random bytes of random length. Every frame is followed by a
 * drain of the output ring, as a consumer in partition P6 would do.
 * Not flight code: no MISRA claim.
*/

#include <stddef.h>
#include <stdint.h>

#include "fsac_gw_1553.h"

static fsac_gw_state_t g_state;
static uint32_t        g_calls;    // calls to fsac_gw_process
static uint32_t        g_popped;   // records taken out of the ring
static uint32_t        g_seed;

static uint32_t lcg(void)
{
    g_seed = (g_seed * 1664525U) + 1013904223U;
    return g_seed;
}

static void put16(uint8_t * p, uint32_t v)
{
    p[0] = (uint8_t)(v & 0xFFU);
    p[1] = (uint8_t)((v >> 8) & 0xFFU);
}

// command word: bits 15..11 RT address, 10 T/R, 9..5 subaddress, 4..0 word count
static uint32_t cmdw(uint32_t rt, uint32_t tr, uint32_t sa, uint32_t n)
{
    return ((rt & 0x1FU) << 11) | ((tr & 1U) << 10) | ((sa & 0x1FU) << 5) | (n & 0x1FU);
}

// one process call, then the ring is drained like a real consumer would
static uint32_t run(const uint8_t * d, uint32_t len, uint32_t frame)
{
    fsac_gw_response_t resp;
    fsac_gw_record_t   rec;
    uint32_t           st;

    st = (uint32_t)fsac_gw_process(&g_state, d, len, frame, &resp);
    g_calls++;
    while (fsac_gw_pop(&g_state, &rec) == 1U)
    {
        g_popped++;
    }
    return st;
}

// receive frame for the navigation hint row (subaddress 1, 4 words); w0 is the first data word
static uint32_t nav_frame(uint8_t * b, uint32_t w0)
{
    put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 0U, 1U, 4U));
    put16(&b[2], w0);
    put16(&b[4], 0U);
    put16(&b[6], 0U);
    put16(&b[8], 0U);
    return 10U;
}

void fsac_itest_gw_init(void)
{
    (void)fsac_gw_init(&g_state);
    g_calls  = 0U;
    g_popped = 0U;
    g_seed   = 12345U;
}

// four calls: three identical valid receives (the third trips the rate limit) and a transmit request
void fsac_itest_gw_flood(uint32_t frame)
{
    uint8_t  b[18];
    uint16_t words[6] = { 1U, 2U, 3U, 4U, 5U, 6U };
    uint32_t i;
    uint32_t len;

    for (i = 0U; i < 3U; i++)
    {
        len = nav_frame(b, 0x0100U);
        (void)run(b, len, frame);
    }

    if ((frame & 1U) == 0U)
    {
        (void)fsac_gw_tx_load(&g_state, FSAC_GW_MSG_FSAC_STATUS, words, (uint8_t)6U, frame);
    }

    put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 1U, 1U, 6U));
    (void)run(b, 2U, frame);
}

// one call whose shape depends on rnd; returns the status code of the gateway
uint32_t fsac_itest_gw_step(uint32_t frame, uint32_t rnd)
{
    uint8_t  b[40];
    uint32_t len = 0U;
    uint32_t i;
    uint32_t n;

    for (i = 0U; i < 40U; i++)
    {
        b[i] = 0U;
    }

    switch (rnd % 9U)
    {
        case 0U:   // valid navigation hint, first word in range
            len = nav_frame(b, (rnd >> 8) & 0x1FFFU);
            break;
        case 1U:   // transmit request, status row
            put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 1U, 1U, 6U));
            len = 2U;
            break;
        case 2U:   // transmit request, snapshot row
            put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 1U, 2U, 4U));
            len = 2U;
            break;
        case 3U:   // broadcast address
            put16(&b[0], cmdw(FSAC_GW_BROADCAST_ADDRESS, 0U, 1U, 4U));
            len = 10U;
            break;
        case 4U:   // wrong address
            put16(&b[0], cmdw(9U, 0U, 1U, 4U));
            len = 10U;
            break;
        case 5U:   // navigation hint out of range
            len = nav_frame(b, 0x4001U);
            break;
        case 6U:   // random bytes of random length 0..40
            len = (rnd >> 8) % 41U;
            for (i = 0U; i < len; i++)
            {
                b[i] = (uint8_t)(lcg() & 0xFFU);
            }
            break;
        case 7U:   // mission mode with a non-zero reserved word
            put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 0U, 3U, 8U));
            put16(&b[2], 3U);
            put16(&b[4], 1U);
            len = 18U;
            break;
        default:   // time synchronisation, any value
            n = 2U;
            put16(&b[0], cmdw(FSAC_GW_RT_ADDRESS, 0U, 2U, n));
            put16(&b[2], rnd & 0xFFFFU);
            put16(&b[4], (rnd >> 16) & 0xFFFFU);
            len = 6U;
            break;
    }

    return run(b, len, frame);
}

uint32_t fsac_itest_gw_calls(void)
{
    return g_calls;
}

uint32_t fsac_itest_gw_popped(void)
{
    return g_popped;
}

// which: 0 accepted_rx, 1 accepted_tx, 2 rej_length, 3 rej_framing, 4 rej_broadcast,
//        5 rej_address, 6 rej_not_listed, 7 rej_range, 8 rej_rate, 9 rej_overrun
uint32_t fsac_itest_gw_counter(uint32_t which)
{
    const fsac_gw_counters_t * c = &g_state.counters;
    uint32_t v[10];

    v[0] = c->accepted_rx;
    v[1] = c->accepted_tx;
    v[2] = c->rej_length;
    v[3] = c->rej_framing;
    v[4] = c->rej_broadcast;
    v[5] = c->rej_address;
    v[6] = c->rej_not_listed;
    v[7] = c->rej_range;
    v[8] = c->rej_rate;
    v[9] = c->rej_overrun;

    return (which < 10U) ? v[which] : 0xFFFFFFFFU;
}