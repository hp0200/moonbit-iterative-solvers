///|
/// Backend that produced an acceptance enclosure. `Fallback` is reserved for
/// certificate-backed paths outside the Krawczyk backends.
pub(all) enum CertificateBackend {
  Affine
  Naive
  Fallback
}

///|
pub fn CertificateBackend::label(self : CertificateBackend) -> String {
  match self {
    Affine => "affine"
    Naive => "naive"
    Fallback => "fallback"
  }
}

///|
/// Self-contained acceptance certificate for a bounded Krawczyk enclosure.
///
/// `box` is the strict-inclusion pre-image `X` for which `K(X) subset int(X)`.
/// It therefore contains the true solution. `endpoint_error_upper` is computed
/// from the candidate and this box. `inverse_approx` is part of the proof, not a
/// trusted secret: the verifier replays the Krawczyk inclusion from public data.
pub struct AcceptanceCertificate {
  matrix : Array[Array[Float]]
  rhs : Array[Float]
  candidate : Array[Float]
  inverse_approx : Array[Array[Float]]
  box : IntervalVector
  endpoint_error_upper : Float
  threshold : Float
  backend : CertificateBackend
  summary : String
}

///|
/// Self-contained refutation certificate for a box-independent residual lower
/// bound: `d_lower > threshold`.
pub struct RefutationCertificate {
  matrix : Array[Array[Float]]
  rhs : Array[Float]
  candidate : Array[Float]
  d_lower : Float
  r_lower : Float
  norm_upper : Float
  threshold : Float
  summary : String
}

///|
/// A terminal verification result compiled into a checkable certificate.
pub(all) enum CredibilityCertificate {
  Acceptance(AcceptanceCertificate)
  Refutation(RefutationCertificate)
}

///|
fn certificate_copy_vector(values : Array[Float]) -> Array[Float] {
  let result : Array[Float] = Array::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    result[i] = values[i]
  }
  result
}

///|
fn certificate_copy_matrix(matrix : Array[Array[Float]]) -> Array[Array[Float]] {
  let result : Array[Array[Float]] = Array::make(matrix.length(), [])
  for i = 0; i < matrix.length(); i = i + 1 {
    result[i] = certificate_copy_vector(matrix[i])
  }
  result
}

///|
fn certificate_copy_box(box : IntervalVector) -> IntervalVector {
  let result : Array[Interval] = Array::make(
    box.length(),
    Interval::new(0.0, 0.0),
  )
  for i = 0; i < box.length(); i = i + 1 {
    result[i] = Interval::new(box.values[i].lower, box.values[i].upper)
  }
  IntervalVector::new(result)
}

///|
fn acceptance_summary(
  backend : CertificateBackend,
  threshold : Float,
  endpoint_error_upper : Float,
  box : IntervalVector,
) -> String {
  let mut summary = "accept|backend=\{backend.label()}|threshold=\{threshold.to_string()}|endpoint=\{endpoint_error_upper.to_string()}|box="
  for i = 0; i < box.length(); i = i + 1 {
    if i > 0 {
      summary = summary + ";"
    }
    summary = summary +
      "[\{box.values[i].lower.to_string()},\{box.values[i].upper.to_string()}]"
  }
  summary
}

///|
fn refutation_summary(
  threshold : Float,
  d_lower : Float,
  r_lower : Float,
  norm_upper : Float,
) -> String {
  "reject|threshold=\{threshold.to_string()}|d_lower=\{d_lower.to_string()}|r_lower=\{r_lower.to_string()}|norm_upper=\{norm_upper.to_string()}"
}

///|
/// Raw constructor. Issuance should use `issue`, which computes the canonical
/// summary; the raw form exists so tests can construct intentionally corrupted
/// certificates and prove that verification does not trust the summary alone.
pub fn AcceptanceCertificate::new(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
  endpoint_error_upper : Float,
  threshold : Float,
  backend : CertificateBackend,
  summary : String,
) -> AcceptanceCertificate {
  {
    matrix: certificate_copy_matrix(matrix),
    rhs: certificate_copy_vector(rhs),
    candidate: certificate_copy_vector(candidate),
    inverse_approx: certificate_copy_matrix(inverse_approx),
    box: certificate_copy_box(box),
    endpoint_error_upper,
    threshold,
    backend,
    summary,
  }
}

///|
pub fn AcceptanceCertificate::issue(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
  threshold : Float,
  backend : CertificateBackend,
) -> AcceptanceCertificate {
  let endpoint = enclosure_error_upper(candidate, box)
  AcceptanceCertificate::new(
    matrix,
    rhs,
    candidate,
    inverse_approx,
    box,
    endpoint,
    threshold,
    backend,
    acceptance_summary(backend, threshold, endpoint, box),
  )
}

///|
pub fn RefutationCertificate::new(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  d_lower : Float,
  r_lower : Float,
  norm_upper : Float,
  threshold : Float,
  summary : String,
) -> RefutationCertificate {
  {
    matrix: certificate_copy_matrix(matrix),
    rhs: certificate_copy_vector(rhs),
    candidate: certificate_copy_vector(candidate),
    d_lower,
    r_lower,
    norm_upper,
    threshold,
    summary,
  }
}

///|
/// Issue a refutation certificate only when the recomputed interval lower
/// bound actually exceeds the threshold.
pub fn RefutationCertificate::issue(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
  threshold : Float,
) -> RefutationCertificate? {
  let r_lower = match r_lower_inf(matrix, rhs, candidate) {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  let norm_upper = norm_upper_inf(matrix)
  let d_lower = match lower_bound_candidate(matrix, rhs, candidate) {
    Option::Some(value) => value
    Option::None => return Option::None
  }
  if !(d_lower > threshold) {
    return Option::None
  }
  Option::Some(
    RefutationCertificate::new(
      matrix,
      rhs,
      candidate,
      d_lower,
      r_lower,
      norm_upper,
      threshold,
      refutation_summary(threshold, d_lower, r_lower, norm_upper),
    ),
  )
}

///|
/// Verify a self-contained certificate against the original inputs.
///
/// TEMPORARY TDD STUB: this first version trusts certificate fields without
/// recomputing them. The forged-certificate test must fail against it before the
/// arithmetic replay implementation replaces this body.
pub fn verify_certificate(
  certificate : CredibilityCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  let _ = certificate
  let _ = matrix
  let _ = rhs
  let _ = candidate
  true
}
