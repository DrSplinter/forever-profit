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
