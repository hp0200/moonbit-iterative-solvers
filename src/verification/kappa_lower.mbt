///|
/// Replayable κ-lower (Neumann lower-bound chain) evidence attached to an
/// acceptance certificate.
///
/// Scope: acceptance side only. The record carries the relative error lower
/// bound produced by `strict_residual_bound` and replays it field by field.
/// This module exposes no verdict type - its public surface is `Self?` and
/// `Bool` - so no code path here can construct `Rejected` or any other terminal
/// state.
pub struct KappaLowerCertificate {
  matrix : Array[Array[Float]]
  rhs : Array[Float]
  candidate : Array[Float]
  inverse_approx : Array[Array[Float]]
  kappa_upper : Float
  d_lower : Float
  threshold : Float
  summary : String
}

///|
fn kappa_lower_summary(
  kappa_upper : Float,
  d_lower : Float,
  threshold : Float,
) -> String {
  let mut text = "kappa-lower|kappa_upper="
  text = text + kappa_upper.to_string()
  text = text + "|d_lower="
  text = text + d_lower.to_string()
  text = text + "|threshold="
  text = text + threshold.to_string()
  text
}

///|
/// Single arithmetic entry point: `compute_kappa_upper` followed by
/// `strict_residual_bound`. No new floating-point assumption is introduced and
/// no relative/absolute conversion is performed.
fn kappa_lower_bound(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  inverse_approx : Array[Array[Float]],
) -> (Float, Float)? {
  let kappa_upper = match compute_kappa_upper(matrix, inverse_approx) {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let d_lower = strict_residual_bound(
    matrix, rhs, candidate, inverse_approx, kappa_upper,
  )
  if !is_finite(kappa_upper) || !is_finite(d_lower) || d_lower < 0.0 {
    return Option::None
  }
  Option::Some((kappa_upper, d_lower))
}

///|
/// Raw constructor used by issuance and by forgery tests.
pub fn KappaLowerCertificate::new(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  inverse_approx : Array[Array[Float]],
  kappa_upper : Float,
  d_lower : Float,
  threshold : Float,
  summary : String,
) -> KappaLowerCertificate {
  {
    matrix: certificate_copy_matrix(matrix),
    rhs: certificate_copy_vector(rhs),
    candidate: certificate_copy_vector(candidate),
    inverse_approx: certificate_copy_matrix(inverse_approx),
    kappa_upper,
    d_lower,
    threshold,
    summary,
  }
}

///|
/// Issue the evidence only when every precondition holds. A lower bound above
/// the accepted threshold contradicts the acceptance claim, so issuance is
/// refused (`None`) instead of producing any verdict change.
pub fn KappaLowerCertificate::issue(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  inverse_approx : Array[Array[Float]],
  threshold : Float,
) -> KappaLowerCertificate? {
  if !matrix_shape_is_valid(matrix) || !matrix_shape_is_valid(inverse_approx) {
    return Option::None
  }
  if matrix.length() != inverse_approx.length() ||
    !matrix_is_finite(matrix) ||
    !matrix_is_finite(inverse_approx) ||
    rhs.length() != matrix.length() ||
    candidate.length() != matrix.length() ||
    !all_finite(rhs) ||
    !all_finite(candidate) ||
    !is_finite(threshold) ||
    threshold < 0.0 {
    return Option::None
  }
  let pair = match kappa_lower_bound(matrix, rhs, candidate, inverse_approx) {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let (kappa_upper, d_lower) = pair
  if d_lower > threshold {
    return Option::None
  }
  Option::Some(
    KappaLowerCertificate::new(
      matrix,
      rhs,
      candidate,
      inverse_approx,
      kappa_upper,
      d_lower,
      threshold,
      kappa_lower_summary(kappa_upper, d_lower, threshold),
    ),
  )
}

///|
/// Independent replay: recompute the lower bound from the certificate's own
/// inputs and compare every float bit-for-bit. Any tampering, any unavailable
/// κ upper bound, and any degenerate bracket returns `false`.
pub fn verify_kappa_lower_certificate(
  certificate : KappaLowerCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  if !certificate_inputs_match(
      certificate.matrix,
      certificate.rhs,
      certificate.candidate,
      matrix,
      rhs,
      candidate,
    ) {
    return false
  }
  if !is_finite(certificate.kappa_upper) ||
    !is_finite(certificate.d_lower) ||
    !is_finite(certificate.threshold) ||
    certificate.d_lower < 0.0 ||
    certificate.threshold < 0.0 ||
    certificate.d_lower > certificate.threshold {
    return false
  }
  let pair = match
    kappa_lower_bound(matrix, rhs, candidate, certificate.inverse_approx) {
    Option::Some(value) => value
    Option::None => return false
  }
  let (kappa_upper, d_lower) = pair
  certificate_float_bits_equal(kappa_upper, certificate.kappa_upper) &&
  certificate_float_bits_equal(d_lower, certificate.d_lower) &&
  certificate.summary ==
  kappa_lower_summary(
    certificate.kappa_upper,
    certificate.d_lower,
    certificate.threshold,
  )
}
