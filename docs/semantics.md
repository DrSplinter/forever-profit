# Economic semantics (initial contract)

## Resources

Resource is Money or Item(id). Money is measured in integer copper. Resources are finite-support maps Resource -> nonnegative integers, with absent keys equal to zero. Addition, componentwise order and partial subtraction are pointwise. Unknown observations are not resource quantities and must be represented separately.

## Actions and plans

An elementary action has a stable ID, input vector I, output vector O, finite execution limit L and nonnegative duration d. One execution maps inventory s to s - I + O iff s >= I. An action may represent an atomic purchase lot, deterministic recipe or vendor sale. A lot need not be divisible. An economy is a finite catalog of uniquely identified actions with snapshot provenance; offers sharing stock must share a capacity constraint.

A plan is a finite sequence of action IDs. Its denotation is sequential execution from a state consisting of inventory, remaining capacities and accumulated duration. Failure is explicit when any prefix lacks inputs, exceeds stock or exceeds a time budget. Identity is the empty plan; then is concatenation; repeat is n-fold concatenation. Plan execution is a partial state transformation. The initial implementation does not introduce a parallel operator: independent actions commute only when both orders are feasible and have identical resulting state.

Action duration, accumulated duration, and any supplied time budget are
nonnegative integer milliseconds bounded by 2^53 − 1. Adapters round required
durations up and any maximum time allowance down when converting to whole
milliseconds. Evaluation fails before adding a duration that would exceed
the budget or the supported range.

An initial state is admissible if it is an initialized or previously returned
state for the same catalog and its elapsed time is within the supplied budget,
if any. Evaluation rejects a state already over budget before executing any
action, including for the empty plan. The empty plan preserves any admissible
state. With a fixed budget, evaluating a concatenation has the same partial
state transformation as evaluating the first plan and resuming with the
second.

Each execution consumes one unit of its per-action limit. The initial
implementation supports at most one shared capacity per action, charged one
unit per execution.

## Laws

Identity and associativity of then; repeat(a,0) = identity; repeat(a,m+n) = then(repeat(a,m),repeat(a,n)). Successful execution never creates negative inventory or capacity. For a successful plan, final inventory equals initial inventory plus the sum of all executed net changes. The converse is false: a balanced cycle can require unavailable seed capital. Test a buy for 100 copper followed by a sell for 110 with initial cash 0.

## Value and objective

A supplied linear liquidation/opportunity-cost price vector maps inventory changes to copper, with cash at face value. Profit is the sum of each net quantity change (final minus initial) times its unit price. A price is required only for a nonzero change. This agrees with V(final) minus V(initial) when both inventories are fully priced and charges the opportunity cost of any owned materials consumed. Explicit zero prices are valid. Unknown prices never default to zero. Show realized cash change separately. The empty plan has zero profit and is feasible from any admissible initial state.

Optimization accepts an economy, initial inventory, valuation and constraints. It maximizes profit among feasible plans whose final net changes are fully priced and returns an ordered plan, final state, profit, cash change, diagnostics and status. An unpriced intermediate change can be reversed by a later action, so continue exploring through such states. Report price coverage independently of solver status. Net balance alone does not establish feasibility.

At equal positive profit, prefer the greater cash increase and then the shorter plan. With no positive-profit plan found, prefer the empty plan. Liquidating existing inventory at its own valuation alone yields zero profit.

Exact optimality is relative to the supplied snapshot and its declared assumptions and constraints. Snapshot execution limits are distinct from solver work and depth limits. A solver must report the best valued plan found as feasible when it cuts off a feasible continuation or leaves the search unfinished. If some fully priced change cannot be scored in the supported exact integer range, it cannot certify optimality. The reference solver enumerates every feasible sequence in small economies. Finite action limits bound the search.

## Deferred extensions

Auction listing consumes item and deposit; sale returns net proceeds and applicable refunded deposit; expiry returns item but loses deposit. Model elapsed time and uncertainty explicitly rather than treating expected proceeds as available cash. A later model will use probability kernels on state and potentially adaptive policies; estimate demand from confirmed sales, not disappearance of listings. Validate actual fees and timings in client. No probability assumptions are part of the deterministic contract.


## Proposed companion contract (M6)

The legacy deterministic contract above remains the reference until the Rust implementation is verified. The companion evaluates individual opportunities, not a portfolio or a globally optimized combination.

### State and denotation

State contains cash in integer copper, inventory by full item variant, remaining offer and recipe capacities, market identity and observations, elapsed time, pending listings, bids and mail, and character requirements. The model explicitly supplies market evolution, stochastic outcomes, fees and settlement rules. Hidden future information is not observable by a plan.

A plan denotes a model-conditional probability kernel from state to explicit success or failure outcomes. Failure retains the state reached before the failed step; previously executed trades are not rolled back. Deterministic actions are point masses. Unknown probability is not a point mass or a uniform distribution: evaluation may be unavailable, with conditional scenarios reported separately.

### Primitive operations

| Operation | Meaning |
| --- | --- |
| buy_vendor | Consume cash and vendor stock; acquire an indivisible lot at the character-specific verified price. |
| sell_vendor | Consume owned items; receive verified vendor proceeds. |
| buyout | Accept an observed whole auction lot; consume cash and offer capacity. |
| bid | Reserve the bid amount subject to verified rules; await an outcome. |
| list | Move owned items to a pending listing and debit the deposit. |
| cancel | Cancel an eligible own listing; model deposit and item return according to verified rules. |
| craft | Consume recipe inputs and capacity; produce outputs if prerequisites are met. |
| disenchant | Consume an item and produce a model-dependent material outcome. |
| wait | Advance elapsed time and jointly evolve market and pending transactions. |
| collect | Collect available mail or settlement; do not make unsettled proceeds spendable. |
| transfer | Move items between venues only when a verified supported mechanism exists. |

Unverified mechanics remain unsupported rather than being approximated silently. Every prefix must be feasible; missing observations are distinct from zero.

### Composition

Identity preserves state. Sequential composition integrates the second kernel over successful outcomes of the first and propagates failures unchanged. Repeat is finite sequential composition. Bind selects the next plan using only observed results; an explicit branch can handle a failed bid or expired listing. Identity and associativity follow from kernel composition on the extended success/failure state space with an absorbing failure. Wait composition requires a consistent time-evolution model and is not unconditional.

### Opportunity pipeline

- Strategy: observed state, catalog and configuration -> finite candidate plans with provenance and prerequisites.
- Evaluator: model, initial state and plan -> evaluation, or explicit unavailable reason.
- Opportunity: candidate plan plus evaluation and prerequisite status.
- Ranker: filter and order independently evaluated opportunities, never assume they can all be executed together.

Economic profit is terminal minus initial value using a declared valuation policy, including residual inventory and owned-material opportunity cost; cash change is separate. Pending items and refundable deposits must not be double counted. Capital required is the maximum cumulative cash shortfall relative to initial cash along execution, with uncertainty reported where relevant. Report horizon, evidence, coverage and model version.

For a finite profit distribution and requested confidence P in (0,1], target X is the largest supported profit with probability of profit >= X at least P. Unknown confidence stays unknown. Rank by X at a common horizon and confidence, with deterministic tie breaking by expected profit and stable candidate ID. Conditional margins without a supported probability belong in a separate group.

Locked candidates retain their unmet requirements and acquisition sources. Their hypothetical operating economics are explicitly conditional on unlocking; acquisition cost is separate and unknown where unavailable.

### Verification gates

Test deterministic equivalence against the Lua fixtures, exact integer arithmetic, insufficient prefix capital, atomic lots, shared capacity, failure propagation, identity and associativity, expiry and settlement, missing prices and probabilities, and locked prerequisites. Real client mechanics and external provider contracts require evidence before release.
