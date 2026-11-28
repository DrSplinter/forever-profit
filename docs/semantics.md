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

A supplied valuation V maps inventory to copper; V includes cash at face value. Initial deterministic implementation uses an explicit linear liquidation/opportunity-cost price vector with documented assumptions and coverage. Unknown prices must not default to zero. Profit = V(final) - V(initial). Initial inventory is not free. Show realized cash change separately. Finite stock, finite action limits and/or explicit finite plan length ensure a bounded search. From an admissible state, the empty plan is feasible and returns zero profit.

Optimization accepts an economy, initial inventory, valuation and constraints, returns an ordered feasible plan, final inventory, profit, diagnostics and solver status (optimal, feasible, or infeasible/invalid as appropriate). Exact optimality is relative to the supplied snapshot, assumptions and bounds. For small cases enumerate all feasible sequences as a reference oracle; a production solver may use pruning, but must label incomplete searches as feasible and never claim unsupported optimality. Net balance alone is insufficient.

## Deferred extensions

Auction listing consumes item and deposit; sale returns net proceeds and applicable refunded deposit; expiry returns item but loses deposit. Model elapsed time and uncertainty explicitly rather than treating expected proceeds as available cash. A later model will use probability kernels on state and potentially adaptive policies; estimate demand from confirmed sales, not disappearance of listings. Validate actual fees and timings in client. No probability assumptions are part of the deterministic contract.
