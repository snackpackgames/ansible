pub mod battle;
pub mod types;

use std::slice;

use crate::battle::{create_default_battle, evaluate_shared_squad_reward, step_battle};
use crate::types::{BattleStepRequest, SharedSquadRewardRequest};

// ============================================================================
// WASM Linear-Memory ABI (invoked by Nakama Go server via wazero)
// ============================================================================

/// Allocates a linear-memory buffer of exact size `len` backed by `Box<[u8]>`,
/// guaranteeing `len == capacity` for [`dealloc`].
#[no_mangle]
pub extern "C" fn alloc(len: usize) -> *mut u8 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    let boxed: Box<[u8]> = vec![0u8; len].into_boxed_slice();
    Box::into_raw(boxed) as *mut u8
}

/// Releases a linear-memory buffer previously allocated by [`alloc`] or [`pack_output`].
///
/// # Safety
/// `ptr` must have been allocated as a `Box<[u8]>` of exact length `len` by [`alloc`]
/// or [`pack_output`] and not yet freed.
#[no_mangle]
pub unsafe extern "C" fn dealloc(ptr: *mut u8, len: usize) {
    if !ptr.is_null() && len > 0 {
        let slice_ptr = std::ptr::slice_from_raw_parts_mut(ptr, len);
        let _ = Box::from_raw(slice_ptr);
    }
}

fn pack_output(bytes: Vec<u8>) -> u64 {
    let boxed: Box<[u8]> = bytes.into_boxed_slice();
    let len = boxed.len() as u64;
    if len == 0 {
        return 0;
    }
    let ptr = Box::into_raw(boxed) as *mut u8 as u64;
    (ptr << 32) | len
}

unsafe fn read_bytes<'a>(ptr: *const u8, len: usize) -> Result<&'a [u8], String> {
    if ptr.is_null() {
        return Err("null input pointer".into());
    }
    Ok(slice::from_raw_parts(ptr, len))
}

fn parse_utf8(bytes: &[u8]) -> Result<String, String> {
    String::from_utf8(bytes.to_vec()).map_err(|e| format!("invalid utf-8: {e}"))
}

#[derive(serde::Deserialize)]
struct NewBattleInput {
    battle_id: String,
    #[serde(deserialize_with = "crate::types::deserialize_u64_from_string_or_int")]
    seed: u64,
}

fn handle_battle_new(input: Result<&[u8], String>) -> Vec<u8> {
    match input
        .and_then(parse_utf8)
        .and_then(|s| serde_json::from_str::<NewBattleInput>(&s).map_err(|e| e.to_string()))
    {
        Ok(inp) => {
            let state = create_default_battle(inp.battle_id, inp.seed);
            serde_json::to_vec(&state).unwrap_or_else(|e| {
                serde_json::json!({ "error": e.to_string() })
                    .to_string()
                    .into_bytes()
            })
        }
        Err(err) => serde_json::json!({ "error": err }).to_string().into_bytes(),
    }
}

fn handle_battle_step(input: Result<&[u8], String>) -> Vec<u8> {
    match input
        .and_then(parse_utf8)
        .and_then(|s| serde_json::from_str::<BattleStepRequest>(&s).map_err(|e| e.to_string()))
    {
        Ok(req) => {
            let resp = step_battle(req);
            serde_json::to_vec(&resp).unwrap_or_else(|e| {
                serde_json::json!({ "ok": false, "error": e.to_string() })
                    .to_string()
                    .into_bytes()
            })
        }
        Err(err) => serde_json::json!({ "ok": false, "error": err })
            .to_string()
            .into_bytes(),
    }
}

fn handle_shared_squad_reward(input: Result<&[u8], String>) -> Vec<u8> {
    match input.and_then(parse_utf8).and_then(|s| {
        serde_json::from_str::<SharedSquadRewardRequest>(&s).map_err(|e| e.to_string())
    }) {
        Ok(req) => {
            let resp = evaluate_shared_squad_reward(&req);
            serde_json::to_vec(&resp).unwrap_or_else(|e| {
                serde_json::json!({ "allowed": false, "reason": e.to_string() })
                    .to_string()
                    .into_bytes()
            })
        }
        Err(err) => serde_json::json!({ "allowed": false, "reason": err })
            .to_string()
            .into_bytes(),
    }
}

/// Initializes a deterministic default 3v3 battle from a JSON input buffer.
///
/// # Safety
/// `ptr` must point to `len` valid readable bytes of UTF-8 JSON in WASM linear memory.
#[no_mangle]
pub unsafe extern "C" fn wasm_battle_new(ptr: *const u8, len: usize) -> u64 {
    pack_output(handle_battle_new(read_bytes(ptr, len)))
}

/// Advances a battle by one turn from a JSON `BattleStepRequest` buffer.
///
/// # Safety
/// `ptr` must point to `len` valid readable bytes of UTF-8 JSON in WASM linear memory.
#[no_mangle]
pub unsafe extern "C" fn wasm_battle_step(ptr: *const u8, len: usize) -> u64 {
    pack_output(handle_battle_step(read_bytes(ptr, len)))
}

/// Evaluates daily-capped cooperation rewards for a shared Drifter Squad borrow.
///
/// # Safety
/// `ptr` must point to `len` valid readable bytes of UTF-8 JSON in WASM linear memory.
#[no_mangle]
pub unsafe extern "C" fn wasm_shared_squad_reward(ptr: *const u8, len: usize) -> u64 {
    pack_output(handle_shared_squad_reward(read_bytes(ptr, len)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::types::*;

    #[test]
    fn default_battle_initializes_sorted_by_speed() {
        let state = create_default_battle("test-1".into(), 42);
        assert_eq!(state.schema_version, 1);
        assert_eq!(state.seq, 0);
        assert_eq!(state.current_turn_idx, 0u32);
        assert_eq!(state.combatants.len(), 6);
        assert_eq!(state.turn_order[0], "drifter_vega"); // speed 16
        assert_eq!(state.turn_order[1], "drifter_syl"); // speed 15
        assert_eq!(state.outcome, BattleOutcome::Ongoing);
    }

    #[test]
    fn turn_pipeline_applies_marked_bonus_and_guard_reduction() {
        let state = create_default_battle("test-2".into(), 99);
        assert_eq!(state.seq, 0);
        // Vega marks Redline Kid
        let step1 = step_battle(BattleStepRequest {
            state,
            action: Some(BattleActionInput {
                actor_id: "drifter_vega".into(),
                skill_id: "deadeye_mark".into(),
                target_id: Some("enemy_deadeye".into()),
            }),
        });
        assert!(step1.ok, "expected ok: {:?}", step1.error);
        assert_eq!(step1.state.seq, 1);
        let deadeye = step1
            .state
            .combatants
            .iter()
            .find(|c| c.id == "enemy_deadeye")
            .unwrap();
        assert!(deadeye
            .statuses
            .iter()
            .any(|s| s.kind == StatusKind::Marked));

        // Syl hits Marked Redline Kid with Holo-Lasso and receives Marked bonus
        let step2 = step_battle(BattleStepRequest {
            state: step1.state,
            action: Some(BattleActionInput {
                actor_id: "drifter_syl".into(),
                skill_id: "holo_lasso".into(),
                target_id: Some("enemy_deadeye".into()),
            }),
        });
        assert!(step2.ok);
        assert_eq!(step2.state.seq, 2);
        let dmg_ev = step2.events.iter().find_map(|e| match e {
            BattleEvent::DamageDealt {
                marked_bonus,
                amount,
                ..
            } => Some((*marked_bonus, *amount)),
            _ => None,
        });
        assert!(dmg_ev.is_some());
        assert!(dmg_ev.unwrap().0, "Marked bonus should trigger");
        assert!(dmg_ev.unwrap().1 > 20);
    }

    #[test]
    fn full_deterministic_battle_reaches_victory_and_replays_identically() {
        fn run_sim(seed: u64) -> (BattleOutcome, u32, u64, i32) {
            let mut state = create_default_battle("sim".into(), seed);
            for _ in 0..40 {
                if state.outcome != BattleOutcome::Ongoing {
                    break;
                }
                let active_id = state.turn_order[state.current_turn_idx as usize].clone();
                let actor = state
                    .combatants
                    .iter()
                    .find(|c| c.id == active_id)
                    .unwrap()
                    .clone();
                let action = if actor.faction == Faction::Player {
                    let target = state
                        .combatants
                        .iter()
                        .find(|c| c.faction == Faction::Enemy && c.alive)
                        .map(|c| c.id.clone());
                    // Use AoE skill if affordable, else basic attack
                    let skill = actor
                        .skills
                        .iter()
                        .find(|s| s.ap_cost <= actor.ap && s.target_mode == TargetMode::AllEnemies)
                        .or_else(|| actor.skills.first())
                        .unwrap();
                    Some(BattleActionInput {
                        actor_id: actor.id,
                        skill_id: skill.id.clone(),
                        target_id: target,
                    })
                } else {
                    None // AI chooses
                };

                let prev_seq = state.seq;
                let resp = step_battle(BattleStepRequest { state, action });
                assert!(resp.ok, "step failed: {:?}", resp.error);
                assert_eq!(resp.state.seq, prev_seq + 1);
                state = resp.state;
            }
            let total_player_hp: i32 = state
                .combatants
                .iter()
                .filter(|c| c.faction == Faction::Player)
                .map(|c| c.hp)
                .sum();
            (state.outcome, state.round, state.seq, total_player_hp)
        }

        let r1 = run_sim(2026);
        let r2 = run_sim(2026);
        assert_eq!(r1, r2, "simulation must be 100% deterministic");
        assert_eq!(r1.0, BattleOutcome::Victory);
    }

    #[test]
    fn shared_squad_reward_enforces_daily_cap_and_blocks_self_borrow() {
        let self_req = SharedSquadRewardRequest {
            lender_user_id: "u1".into(),
            borrower_user_id: "u1".into(),
            squad_power_tier: 3,
            earned_today: 0,
            daily_cap: 100,
        };
        assert!(!evaluate_shared_squad_reward(&self_req).allowed);

        let near_cap = SharedSquadRewardRequest {
            lender_user_id: "u1".into(),
            borrower_user_id: "u2".into(),
            squad_power_tier: 3, // base 30
            earned_today: 85,
            daily_cap: 100,
        };
        let res = evaluate_shared_squad_reward(&near_cap);
        assert!(res.allowed);
        assert_eq!(res.lender_scrap_granted, 15);
        assert_eq!(res.new_earned_today, 100);
        assert!(res.cap_reached);
    }

    #[test]
    fn wasm_alloc_and_dealloc_roundtrip_is_safe() {
        let zero_ptr = alloc(0);
        assert!(zero_ptr.is_null());
        unsafe { dealloc(zero_ptr, 0) };

        let ptr = alloc(64);
        assert!(!ptr.is_null());
        unsafe {
            std::ptr::write_bytes(ptr, 0xAB, 64);
            dealloc(ptr, 64);
        }

        // Verify boxed slice preserves exact length matching dealloc layout even when Vec has spare capacity.
        let mut v = Vec::with_capacity(128);
        v.extend_from_slice(b"hello");
        assert!(v.capacity() > v.len());
        let boxed: Box<[u8]> = v.into_boxed_slice();
        let len = boxed.len();
        assert_eq!(len, 5);
        let raw_ptr = Box::into_raw(boxed) as *mut u8;
        unsafe { dealloc(raw_ptr, len) };
    }

    #[test]
    fn wasm_entrypoint_error_paths_emit_valid_json_with_quotes_and_backslashes() {
        // Malformed JSON containing quotes and backslashes that serde_json includes in error context.
        let bad_payload = br#"{"battle_id": "bad\"quote\\slash", "seed": "not\"a\\num"}"#;

        let new_out = handle_battle_new(Ok(bad_payload));
        let new_val: serde_json::Value =
            serde_json::from_slice(&new_out).expect("wasm_battle_new error must be valid JSON");
        assert!(new_val["error"].as_str().is_some());

        let step_out = handle_battle_step(Ok(bad_payload));
        let step_val: serde_json::Value =
            serde_json::from_slice(&step_out).expect("wasm_battle_step error must be valid JSON");
        assert_eq!(step_val["ok"], serde_json::Value::Bool(false));
        assert!(step_val["error"].as_str().is_some());

        let reward_out = handle_shared_squad_reward(Ok(bad_payload));
        let reward_val: serde_json::Value = serde_json::from_slice(&reward_out)
            .expect("wasm_shared_squad_reward error must be valid JSON");
        assert_eq!(reward_val["allowed"], serde_json::Value::Bool(false));
        assert!(reward_val["reason"].as_str().is_some());

        // Also test explicit error message containing literal quotes and backslashes + invalid UTF-8.
        let quoted_err = r#"bad "quoted" \path\ error"#;
        let new_err = handle_battle_new(Err(quoted_err.into()));
        let parsed: serde_json::Value = serde_json::from_slice(&new_err).unwrap();
        assert_eq!(parsed["error"].as_str().unwrap(), quoted_err);

        let bad_utf8 = handle_battle_step(Ok(&[0xff, 0xfe]));
        let parsed_utf8: serde_json::Value = serde_json::from_slice(&bad_utf8).unwrap();
        assert_eq!(parsed_utf8["ok"], serde_json::Value::Bool(false));
        assert!(parsed_utf8["error"]
            .as_str()
            .unwrap()
            .contains("invalid utf-8"));
    }

    #[test]
    fn battle_state_schema_and_string_or_int_seed_roundtrip() {
        // u64::MAX exceeds JS Number.MAX_SAFE_INTEGER (2^53 - 1) and must roundtrip as JSON string.
        let max_seed_input = format!(r#"{{"battle_id":"js-safe","seed":"{}"}}"#, u64::MAX);
        let out_str = handle_battle_new(Ok(max_seed_input.as_bytes()));
        let val: serde_json::Value = serde_json::from_slice(&out_str).unwrap();
        assert_eq!(val["schema_version"], 1);
        assert_eq!(val["seq"], 0);
        assert_eq!(val["seed"].as_str(), Some(u64::MAX.to_string().as_str()));
        assert!(val["rng_state"].is_string());

        let parsed_state: BattleState = serde_json::from_slice(&out_str).unwrap();
        assert_eq!(parsed_state.seed, u64::MAX);
        assert_eq!(parsed_state.schema_version, 1);
        assert_eq!(parsed_state.seq, 0);

        // Existing Go callers passing numeric seed must also succeed.
        let int_seed_input = br#"{"battle_id":"go-int","seed":42}"#;
        let out_int = handle_battle_new(Ok(int_seed_input));
        let int_state: BattleState = serde_json::from_slice(&out_int).unwrap();
        assert_eq!(int_state.seed, 42);

        // Negative or non-numeric seeds must be rejected cleanly with valid JSON errors.
        for bad in [
            br#"{"battle_id":"neg","seed":-1}"#.as_slice(),
            br#"{"battle_id":"nan","seed":"abc"}"#.as_slice(),
        ] {
            let err_out = handle_battle_new(Ok(bad));
            let err_val: serde_json::Value = serde_json::from_slice(&err_out).unwrap();
            assert!(err_val["error"].is_string());
        }
    }
}
