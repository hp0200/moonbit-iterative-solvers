///|
fn krawczyk_contains(
  box : @verification.IntervalVector,
  index : Int32,
  value : Float,
) -> Bool {
  box.values[index].lower <= value && value <= box.values[index].upper
}

///|
test "krawczyk operator contains the scalar solution" {
  let matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(2.0, 2.0)],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(4.0, 4.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[0.5]]
  let box = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 3.0),
  ])
  let image = @verification.krawczyk_operator(matrix, b, inverse_approx, box)
  assert_true(krawczyk_contains(image, 0, 2.0))
}

///|
test "interval newton proves a bounded scalar solution" {
  let matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(2.0, 2.0)],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(4.0, 4.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[0.5]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 3.0),
  ])
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 20, 1.0e-6,
    ) {
    ProvenBounded(box) => assert_true(krawczyk_contains(box, 0, 2.0))
    ProvenContradiction => abort("unexpected contradiction")
    NotVerifiable => abort("expected a bounded proof")
  }
}

///|
test "interval newton detects a contradiction" {
  let matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(1.0, 1.0)],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(3.0, 3.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[1.0]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(0.0, 1.0),
  ])
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 10, 1.0e-6,
    ) {
    ProvenContradiction => ()
    _ => abort("expected a contradiction proof")
  }
}

///|
test "interval newton does not claim proof without contraction" {
  let matrix : Array[Array[@verification.Interval]] = [
    [@verification.Interval::new(1.0, 1.0)],
  ]
  let b = @verification.IntervalVector::new([
    @verification.Interval::new(1.0, 1.0),
  ])
  let inverse_approx : Array[Array[Float]] = [[0.0]]
  let initial_box = @verification.IntervalVector::new([
    @verification.Interval::new(-10.0, 10.0),
  ])
  match
    @verification.interval_newton(
      matrix, b, inverse_approx, initial_box, 3, 1.0e-6,
    ) {
    NotVerifiable => ()
    _ => abort("expected NotVerifiable without contraction")
  }
}
