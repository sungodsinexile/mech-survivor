# Combat phase 1 — contact and resource readability

## Hypothesis

Combat should create positional opportunities, not a parallel damage game. A body check is ordinary lateral thrust into another machine, with a cost, mutual momentum transfer, and active recovery. Before adding limb attacks, find out whether contact is rewarding at racing speed and whether it creates useful differences between frames.

Owner playtest finding (qualitative): after grazing a wall the player may attempt a planned boost only to discover that energy has disappeared. The corner-mounted resource gauge takes attention away from the road. This may be a readability issue, a resource coupling issue, or both. Separate these variables. Momentum loss may already be a sufficient wall penalty; no need to layer on punishment just to make walls important.

## Set up and compare

- **Session → Piloting laboratory → Body check / Light peer or Heavy peer.** Both begin at 55 m/s alongside one another, with the peer 3.6 m to the right. The peer uses ordinary throttle/brake to maintain approximately 55 m/s; it does not avoid, attack, snap to a line or receive velocity overrides. R1/C to shunt toward the peer, L1/Z to evade. Try no contact, a deliberate check, and a miss. Press Start/Enter for another matched rolling entry.
- Both use the current runtime frame tunes. Select your own frame independently. Inspect the contact count, active-shunt contacts, relative normal approach speed, nominal impulse-derived velocity change and peer speed/relative lateral gap. Export both trajectories and resource histories with the normal lab telemetry button. The shunt count is a classification of contact during a thrust directed toward the peer, not proof of player intent or a score.
- **Visuals → Energy HUD (race): Center or Corner.** Center is the provisional presentation default, below the road focus in screen space. It displays current energy, shunt readiness/cost marker, pulse boost marker if applicable, and armor when independent. Corner preserves the existing location. No change to physics. Compare on the same race and resource model; at small window sizes the central strip sits higher to avoid the help text. Toggle help independently.
- **Experiments → Resource model:** Shared remains the default baseline. Separate is historical (independent pools but impacts delay both recharges). **Decoupled** is the new comparator: independent armor and propulsion, impacts spend/delay only armor, ordinary energy recharge continues. Throttle, brake, grip, boost, shunt, impact cost, armor cushioning, wall momentum loss and active recovery are otherwise unchanged. Armor remains recoverable protection rather than lethal health. This deliberately reuses frame capacity and recharge tuning for both pools; independent armor balance is deferred. Decoupled has its own solo ghost namespace.
- Compare Shared/Corner vs Shared/Center first, then Shared/Center vs Decoupled/Center. Historical Separate helps distinguish deduction from delayed recharge. Keep frame tunes and track fixed, then repeat across courses and frames. Ask whether boost denials feel predictable, contact creates genuine passing opportunities, misses are costly and recovery remains possible. Don't decide based on lap time alone.

## Boundaries

The existing pack contact impulse, closing speed threshold, mass scaling, impact cost, per-pair cooldown, and movement physics are unchanged. No extra damage, auto-targeting, stun, melee, kill rewards, AI aggression, or elimination. Observer feedback differentiates a shunt contact from ordinary contact. The lab's targets are controlled pace references, not new competitive AI. Grounded contact test ends at the arena boundary; press reset to repeat. Corner combat and converging lanes can later be built with the Track Lab; don't change track or rival behavior simultaneously.

Next, if physical checking is useful, test one dedicated shove against it. Only then consider brace/kick, defensive options, deliberate racecraft, or ranged disruption. Keep racing the objective. Separate resource mode remains a hypothesis, not a final balance decision.
