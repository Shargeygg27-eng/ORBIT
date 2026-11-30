// SPDX-License-Identifier: GPL-3.0-only
// Pure, allocation-free decision layer. No Rust runtime or shared global state.
// A plain object file avoids linking a second Rust standard library beside Ferrum.
#![cfg_attr(not(test), no_std)]

const XRAY: u32 = 1;
const FERRUM: u32 = 2;
const SING: u32 = 3;
const MIHOMO: u32 = 4;
const MASK: u32 = (1 << XRAY) | (1 << FERRUM) | (1 << SING) | (1 << MIHOMO);

#[inline]
fn allowed(mask: u32, engine: u32) -> bool {
    mask & (1u32 << engine) != 0
}

/// ABI v1. choice=0 automatic, 1..4 explicit. Low nibble is first candidate.
/// Returns zero for incompatible or invalid input. No credentials enter Rust.
#[no_mangle]
pub extern "C" fn orbit_controller_plan_v1(choice: u32, mask: u32) -> u32 {
    if mask & !MASK != 0 { return 0; }
    match choice {
        1..=4 => if allowed(mask, choice) { choice } else { 0 },
        0 => {
            let mut plan = 0u32;
            // Prepending reverses the order: sing-box, Mihomo, Ferrum, Xray.
            if allowed(mask, XRAY) { plan = XRAY; }
            if allowed(mask, FERRUM) { plan = (plan << 4) | FERRUM; }
            if allowed(mask, MIHOMO) { plan = (plan << 4) | MIHOMO; }
            if allowed(mask, SING) { plan = (plan << 4) | SING; }
            plan
        }
        _ => 0
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn auto_order_and_manual_strictness() {
        assert_eq!(orbit_controller_plan_v1(0, MASK), 0x1243);
        assert_eq!(orbit_controller_plan_v1(0, 1 << XRAY), XRAY);
        assert_eq!(orbit_controller_plan_v1(0, (1 << XRAY) | (1 << FERRUM)), 0x12);
        assert_eq!(orbit_controller_plan_v1(FERRUM, 1 << XRAY), 0);
        assert_eq!(orbit_controller_plan_v1(SING, MASK), SING);
        assert_eq!(orbit_controller_plan_v1(5, MASK), 0);
        assert_eq!(orbit_controller_plan_v1(0, 1 << 31), 0);
        assert_eq!(orbit_controller_plan_v1(0, 0), 0);
    }
    #[test]
    fn all_masks_never_select_incompatible_or_duplicate() {
        for mask in 0..=MASK {
            if mask & !MASK != 0 { continue; }
            let mut plan = orbit_controller_plan_v1(0, mask);
            let mut seen = 0;
            while plan != 0 {
                let candidate = plan & 15;
                assert!((1..=4).contains(&candidate));
                assert!(allowed(mask, candidate));
                assert!(!allowed(seen, candidate));
                seen |= 1 << candidate;
                plan >>= 4;
            }
            assert_eq!(mask, seen);
        }
    }
}
