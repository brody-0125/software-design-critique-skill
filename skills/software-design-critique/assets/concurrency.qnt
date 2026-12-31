// Compares check-then-act (racy) with an atomic reservation (atomic). Adapt the state, actions, and property.
module stock {
  const ATOMIC: bool
  pure val WORKERS = Set("w1", "w2", "w3")
  var stock: int
  var pc: str -> str
  action init = all { stock' = 1, pc' = WORKERS.mapBy(w => "start") }
  action check(w) = all { not(ATOMIC), pc.get(w) == "start",
    pc' = pc.set(w, if (stock > 0) "ok" else "rejected"), stock' = stock }
  action act(w) = all { pc.get(w) == "ok",
    stock' = if (stock > 0) stock - 1 else 0, pc' = pc.set(w, "sold") }
  action reserve(w) = all { ATOMIC, pc.get(w) == "start",
    stock' = if (stock > 0) stock - 1 else stock,
    pc' = pc.set(w, if (stock > 0) "sold" else "rejected") }
  action step = { nondet w = WORKERS.oneOf()
    any { check(w), act(w), reserve(w), stutter } }
  // Idle is always possible. Do not count it as work when checking for stalls.
  action stutter = all { stock' = stock, pc' = pc }
  // Reachability check: this is expected to be violated
  val neverSold = WORKERS.filter(w => pc.get(w) == "sold").size() == 0
  // The property that must hold
  val noOversell = WORKERS.filter(w => pc.get(w) == "sold").size() <= 1
}
module racy { import stock(ATOMIC = false).* }
module atomic { import stock(ATOMIC = true).* }
