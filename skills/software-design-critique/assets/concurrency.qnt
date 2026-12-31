// 확인 후 차감(racy)과 원자적 예약(atomic)을 비교한다. 상태, 액션, 속성을 대상 설계에 맞게 바꾼다.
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
  // 할 일이 끝난 상태를 교착으로 오인하지 않게 한다
  action stutter = all { stock' = stock, pc' = pc }
  // 도달성 점검: 위반으로 나와야 정상이다
  val neverSold = WORKERS.filter(w => pc.get(w) == "sold").size() == 0
  // 지켜야 할 속성
  val noOversell = WORKERS.filter(w => pc.get(w) == "sold").size() <= 1
}
module racy { import stock(ATOMIC = false).* }
module atomic { import stock(ATOMIC = true).* }
