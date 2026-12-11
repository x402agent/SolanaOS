extern crate percolator;
use percolator::*;
use std::io::{self, BufRead};

fn checked<T: std::fmt::Display>(f: impl FnOnce() -> T + std::panic::UnwindSafe) -> String {
    match std::panic::catch_unwind(f) {
        Ok(value) => value.to_string(),
        Err(_) => "error:overflow".to_string(),
    }
}

fn main() {
    std::panic::set_hook(Box::new(|_| {}));
    let params = RiskParams {
        warmup_period_slots: 100, maintenance_margin_bps: 500, initial_margin_bps: 1000,
        trading_fee_bps: 0, max_accounts: 64, new_account_fee: U128::new(0),
        maintenance_fee_per_slot: U128::new(0), max_crank_staleness_slots: 100,
        liquidation_fee_bps: 0, liquidation_fee_cap: U128::new(0), liquidation_buffer_bps: 0,
        min_liquidation_abs: U128::new(0), min_initial_deposit: U128::new(2),
        min_nonzero_mm_req: 1, min_nonzero_im_req: 2, insurance_floor: U128::new(0),
    };
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let fields: Vec<&str> = line.split_whitespace().collect();
        assert_eq!(fields.len(), 28);
        let n = |i: usize| fields[i].parse::<u128>().unwrap();
        let z = |i: usize| fields[i].parse::<i128>().unwrap();
        let mode = |i| match n(i) { 0 => SideMode::Normal, 1 => SideMode::DrainOnly, _ => SideMode::ResetPending };
        let mut m = RiskEngine::new(params);
        m.vault = U128::new(n(0)); m.insurance_fund.balance = U128::new(n(1));
        m.c_tot = U128::new(n(2)); m.pnl_matured_pos_tot = n(3);
        m.adl_mult_long = n(4); m.adl_mult_short = n(5);
        m.adl_epoch_long = n(6) as u64; m.adl_epoch_short = n(7) as u64;
        m.oi_eff_long_q = n(8); m.oi_eff_short_q = n(9);
        m.side_mode_long = mode(10); m.side_mode_short = mode(11);
        m.params.maintenance_margin_bps = n(12) as u64;
        m.params.initial_margin_bps = n(13) as u64;
        m.params.min_nonzero_mm_req = n(14); m.params.min_nonzero_im_req = n(15);
        let a = &mut m.accounts[0];
        a.capital = U128::new(n(16)); a.pnl = z(17); a.reserved_pnl = n(18);
        a.fee_credits = I128::new(z(19)); a.position_basis_q = z(20);
        a.adl_a_basis = n(21); a.adl_epoch_snap = n(22) as u64;
        let a = &m.accounts[0];
        let (num, den) = m.haircut_ratio();
        let oi = oracle_bilateral(&m, z(24), z(25), z(26), z(27));
        let oi = match oi { Ok((l,s)) => format!("{l},{s}"), Err(e) => format!("error:{e:?}") };
        let gate = match oracle_gate(&m, z(24), z(25), z(26), z(27)) {
            Ok(()) => "ok".to_string(), Err(e) => format!("error:{e:?}") };
        println!("{} {} {} {} {} {} {} {} {} {} {} {} {} {}",
            num, den, m.released_pos(0), m.effective_matured_pnl(0),
            m.account_equity_maint_raw(a), m.account_equity_net(a,n(23) as u64),
            m.account_equity_init_raw(a,0), m.account_equity_init_net(a,0),
            checked(|| m.effective_pos_q(0)), checked(|| m.is_above_maintenance_margin(a,0,n(23) as u64)),
            checked(|| m.is_above_initial_margin(a,0,n(23) as u64)), m.check_conservation(), oi, gate);
    }
}
