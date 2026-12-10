///|
// WP-3: explicit (1+epsilon) residual margin.
//
// The exact residual is evaluated in Double. For Float32 operands every product
// a_i*b_j is exact in Double, and the reference accumulation has at most a few
// terms, so Double is a valid high-precision oracle here.

///|
fn arm_exact_residual(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
) -> Double {
  let size = left.coeffs.length()
  if right.coeffs.length() > size {
    return 0.0
  }
  let mut residual = 0.0
  for i = 0; i < size; i = i + 1 {
    let a = left.coeffs[i].to_double()
    let b = right.coeffs[i].to_double()
    residual = residual + 0.5 * Double::abs(a * b)
    for j = 0; j < size; j = j + 1 {
      if i != j {
        residual = residual + Double::abs(a * right.coeffs[j].to_double())
      }
    }
  }
  residual
}

///|
test "affine residual safety factor is an explicit IEEE gamma bound" {
  let one = @verification.affine_residual_safety_factor(1)
  let ten = @verification.affine_residual_safety_factor(10)
  let thousand = @verification.affine_residual_safety_factor(1000)
  println("ARM factors 1=\{one} 10=\{ten} 1000=\{thousand}")
  assert_true(one > 1.0)
  assert_true(ten > one)
  assert_true(thousand > ten)
  assert_true(@verification.affine_residual_safety_factor(0) >= 1.0)
}

///|
test "affine residual absorption dominates the exact residual with margin" {
  let seed : Int32 = 2026121101
  let mut checked : Int32 = 0
  let mut unrounded_undercounts : Int32 = 0
  let mut margin_violations : Int32 = 0
  for index = 0; index < 1000; index = index + 1 {
    let pair = match rr_make_pair(4, seed, index) {
      Some(value) => value
      None => continue
    }
    let (left, right) = pair
    let size = left.coeffs.length()
    let product = match left.mul(right, size) {
      Ok(value) => value
      Err(_) => continue
    }
    let exact = arm_exact_residual(left, right)
    let unrounded = Float::from_double(exact)
    if unrounded.to_double() < exact {
      unrounded_undercounts = unrounded_undercounts + 1
    }
    let factor = @verification.affine_residual_safety_factor(
      size + size * (size - 1) + 1,
    )
    let absorbed = product.coeffs[size]
    if absorbed.to_double() < exact * factor.to_double() {
      margin_violations = margin_violations + 1
      if margin_violations <= 3 {
        println(
          "ARM margin violation seed=\{seed} index=\{index} size=\{size} exact=\{exact} factor=\{factor} absorbed=\{absorbed}",
        )
      }
    }
    checked = checked + 1
  }
  println(
    "ARM corpus checked=\{checked} unrounded_undercounts=\{unrounded_undercounts} margin_violations=\{margin_violations}",
  )
  assert_true(checked >= 1000)
  assert_true(unrounded_undercounts > 0)
  assert_eq(margin_violations, 0)
}
