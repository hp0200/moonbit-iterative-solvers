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
/// It therefore contains the true solution. `certified_box` is the canonical
/// intersection `X intersect K(X)` used for the candidate endpoint bound; it is
/// usually tighter than the proof box and is replayed by the verifier. Issuance
/// canonicalizes both boxes with the fixed naive Krawczyk operator so affine
/// producers and the minimal verifier share one replayable proof format.
/// `endpoint_error_upper` is computed from the candidate and `certified_box`.
/// `inverse_approx` is part of the proof, not a trusted secret: the verifier
/// replays the Krawczyk inclusion from public data.
pub struct AcceptanceCertificate {
  matrix : Array[Array[Float]]
  rhs : Array[Float]
  candidate : Array[Float]
  inverse_approx : Array[Array[Float]]
  box : IntervalVector
  certified_box : IntervalVector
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
/// Replayable box-exclusion witness.
///
/// `box` is a Krawczyk pre-image `X` for which the fixed naive image satisfies
/// `X_j intersect K_j(X) = empty` in at least one component. `image` stores the
/// canonical naive `K(X)` endpoints. This proves only that the caller-supplied
/// box has no solution. It does not bound the candidate error and cannot justify
/// rejecting the candidate; `Judgment` exposes it only through `JudgmentAdvice`.
pub struct ContradictionCertificate {
  matrix : Array[Array[Float]]
  rhs : Array[Float]
  inverse_approx : Array[Array[Float]]
  box : IntervalVector
  image : IntervalVector
  summary : String
}

///|
/// Replayable verification evidence. Acceptance and Refutation are the only
/// candidate-bound proof forms. Contradiction is a box-exclusion witness and is
/// never admissible as a terminal judgment.
pub(all) enum CredibilityCertificate {
  Acceptance(AcceptanceCertificate)
  Refutation(RefutationCertificate)
  Contradiction(ContradictionCertificate)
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
  certified_box : IntervalVector,
) -> String {
  let mut summary = "accept|backend=\{backend.label()}|threshold=\{threshold.to_string()}|endpoint=\{endpoint_error_upper.to_string()}|proof="
  for i = 0; i < box.length(); i = i + 1 {
    if i > 0 {
      summary = summary + ";"
    }
    summary = summary +
      "[\{box.values[i].lower.to_string()},\{box.values[i].upper.to_string()}]"
  }
  summary = summary + "|certified="
  for i = 0; i < certified_box.length(); i = i + 1 {
    if i > 0 {
      summary = summary + ";"
    }
    summary = summary +
      "[\{certified_box.values[i].lower.to_string()},\{certified_box.values[i].upper.to_string()}]"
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
fn certificate_box_text(box : IntervalVector) -> String {
  let mut text = ""
  for i = 0; i < box.length(); i = i + 1 {
    if i > 0 {
      text = text + ";"
    }
    text = text +
      "[\{box.values[i].lower.to_string()},\{box.values[i].upper.to_string()}]"
  }
  text
}

///|
fn contradiction_summary(
  box : IntervalVector,
  image : IntervalVector,
) -> String {
  "contradiction|proof=\{certificate_box_text(box)}|image=\{certificate_box_text(image)}"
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
  certified_box? : IntervalVector,
) -> AcceptanceCertificate {
  let canonical_certified_box = match certified_box {
    Some(value) => value
    Option::None => box
  }
  {
    matrix: certificate_copy_matrix(matrix),
    rhs: certificate_copy_vector(rhs),
    candidate: certificate_copy_vector(candidate),
    inverse_approx: certificate_copy_matrix(inverse_approx),
    box: certificate_copy_box(box),
    certified_box: certificate_copy_box(canonical_certified_box),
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
  certified_box? : IntervalVector,
) -> AcceptanceCertificate {
  let canonical_certified_box = match certified_box {
    Some(value) => value
    Option::None => box
  }
  let endpoint = enclosure_error_upper(candidate, canonical_certified_box)
  AcceptanceCertificate::new(
    matrix,
    rhs,
    candidate,
    inverse_approx,
    box,
    endpoint,
    threshold,
    backend,
    acceptance_summary(
      backend, threshold, endpoint, box, canonical_certified_box,
    ),
    certified_box=canonical_certified_box,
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
pub fn ContradictionCertificate::new(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
  image : IntervalVector,
  summary : String,
) -> ContradictionCertificate {
  {
    matrix: certificate_copy_matrix(matrix),
    rhs: certificate_copy_vector(rhs),
    inverse_approx: certificate_copy_matrix(inverse_approx),
    box: certificate_copy_box(box),
    image: certificate_copy_box(image),
    summary,
  }
}

///|
/// Issue a contradiction certificate only when the fixed naive Krawczyk image
/// of `box` is disjoint from `box` in at least one component. Affine-only
/// contradictions that cannot be replayed by the naive operator produce no
/// certificate.
pub fn ContradictionCertificate::issue(
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  inverse_approx : Array[Array[Float]],
  box : IntervalVector,
) -> ContradictionCertificate? {
  if box.length() != matrix.length() ||
    inverse_approx.length() != matrix.length() {
    return Option::None
  }
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) => return Option::None
  }
  let rhs_intervals = point_interval_vector(rhs)
  let image = match
    try_krawczyk_operator(matrix_intervals, rhs_intervals, inverse_approx, box) {
    Ok(value) => value
    Err(_) => return Option::None
  }
  let mut disjoint = false
  for i = 0; i < box.length(); i = i + 1 {
    match interval_intersection(box.values[i], image.values[i]) {
      None => disjoint = true
      Some(_) => ()
    }
  }
  if !disjoint {
    return Option::None
  }
  Option::Some(
    ContradictionCertificate::new(
      matrix,
      rhs,
      inverse_approx,
      box,
      image,
      contradiction_summary(box, image),
    ),
  )
}

///|
fn certificate_float_bits_equal(left : Float, right : Float) -> Bool {
  left.reinterpret_as_uint() == right.reinterpret_as_uint()
}

///|
fn certificate_vector_bits_equal(
  left : Array[Float],
  right : Array[Float],
) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for i = 0; i < left.length(); i = i + 1 {
    if !certificate_float_bits_equal(left[i], right[i]) {
      return false
    }
  }
  true
}

///|
fn certificate_matrix_bits_equal(
  left : Array[Array[Float]],
  right : Array[Array[Float]],
) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for i = 0; i < left.length(); i = i + 1 {
    if !certificate_vector_bits_equal(left[i], right[i]) {
      return false
    }
  }
  true
}

///|
fn certificate_inputs_match(
  certificate_matrix : Array[Array[Float]],
  certificate_rhs : Array[Float],
  certificate_candidate : Array[Float],
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  certificate_matrix_bits_equal(certificate_matrix, matrix) &&
  certificate_vector_bits_equal(certificate_rhs, rhs) &&
  certificate_vector_bits_equal(certificate_candidate, candidate)
}

///|
fn certificate_box_is_valid(box : IntervalVector) -> Bool {
  for value in box.values {
    if !value.is_valid() {
      return false
    }
  }
  true
}

///|
fn certificate_box_bits_equal(
  left : IntervalVector,
  right : IntervalVector,
) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for i = 0; i < left.length(); i = i + 1 {
    if !certificate_float_bits_equal(
        left.values[i].lower,
        right.values[i].lower,
      ) ||
      !certificate_float_bits_equal(left.values[i].upper, right.values[i].upper) {
      return false
    }
  }
  true
}

///|
fn certificate_matrix_shape_is_square(matrix : Array[Array[Float]]) -> Bool {
  if matrix.length() == 0 {
    return false
  }
  for row in matrix {
    if row.length() != matrix.length() {
      return false
    }
  }
  true
}

///|
fn verify_acceptance_certificate(
  certificate : AcceptanceCertificate,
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
  if !certificate_matrix_shape_is_square(matrix) ||
    rhs.length() != matrix.length() ||
    candidate.length() != matrix.length() ||
    certificate.box.length() != matrix.length() ||
    certificate.certified_box.length() != matrix.length() ||
    certificate.inverse_approx.length() != matrix.length() ||
    !certificate_box_is_valid(certificate.box) ||
    !certificate_box_is_valid(certificate.certified_box) ||
    !is_finite(certificate.threshold) ||
    certificate.threshold < 0.0 ||
    !is_finite(certificate.endpoint_error_upper) ||
    certificate.endpoint_error_upper < 0.0 {
    return false
  }
  let endpoint = enclosure_error_upper(candidate, certificate.certified_box)
  if !certificate_float_bits_equal(endpoint, certificate.endpoint_error_upper) ||
    endpoint > certificate.threshold {
    return false
  }
  let expected_summary = acceptance_summary(
    certificate.backend,
    certificate.threshold,
    certificate.endpoint_error_upper,
    certificate.box,
    certificate.certified_box,
  )
  if certificate.summary != expected_summary {
    return false
  }
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) => return false
  }
  let rhs_intervals = point_interval_vector(rhs)
  let image = match
    try_krawczyk_operator(
      matrix_intervals,
      rhs_intervals,
      certificate.inverse_approx,
      certificate.box,
    ) {
    Ok(value) => value
    Err(_) => return false
  }
  if !vector_is_strictly_inside(image, certificate.box) {
    return false
  }
  let intersection = match intersect_interval_vectors(certificate.box, image) {
    Ok(Option::Some(value)) => value
    Ok(Option::None) => return false
    Err(_) => return false
  }
  certificate_box_bits_equal(intersection, certificate.certified_box)
}

///|
fn verify_refutation_certificate(
  certificate : RefutationCertificate,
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
  if !certificate_matrix_shape_is_square(matrix) ||
    rhs.length() != matrix.length() ||
    candidate.length() != matrix.length() ||
    !is_finite(certificate.threshold) ||
    certificate.threshold < 0.0 ||
    !is_finite(certificate.d_lower) ||
    !is_finite(certificate.r_lower) ||
    !is_finite(certificate.norm_upper) {
    return false
  }
  let r_lower = match r_lower_inf(matrix, rhs, candidate) {
    Option::Some(value) => value
    Option::None => return false
  }
  let norm_upper = norm_upper_inf(matrix)
  let d_lower = match lower_bound_candidate(matrix, rhs, candidate) {
    Option::Some(value) => value
    Option::None => return false
  }
  if !certificate_float_bits_equal(r_lower, certificate.r_lower) ||
    !certificate_float_bits_equal(norm_upper, certificate.norm_upper) ||
    !certificate_float_bits_equal(d_lower, certificate.d_lower) ||
    !(d_lower > certificate.threshold) {
    return false
  }
  certificate.summary ==
  refutation_summary(
    certificate.threshold,
    certificate.d_lower,
    certificate.r_lower,
    certificate.norm_upper,
  )
}

///|
fn verify_contradiction_certificate(
  certificate : ContradictionCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  _candidate : Array[Float],
) -> Bool {
  if !certificate_matrix_bits_equal(certificate.matrix, matrix) ||
    !certificate_vector_bits_equal(certificate.rhs, rhs) {
    return false
  }
  if !certificate_matrix_shape_is_square(matrix) ||
    rhs.length() != matrix.length() ||
    certificate.box.length() != matrix.length() ||
    certificate.image.length() != matrix.length() ||
    certificate.inverse_approx.length() != matrix.length() ||
    !certificate_box_is_valid(certificate.box) ||
    !certificate_box_is_valid(certificate.image) {
    return false
  }
  let matrix_intervals = match real_matrix_as_intervals(matrix) {
    Ok(value) => value
    Err(_) => return false
  }
  let rhs_intervals = point_interval_vector(rhs)
  let image = match
    try_krawczyk_operator(
      matrix_intervals,
      rhs_intervals,
      certificate.inverse_approx,
      certificate.box,
    ) {
    Ok(value) => value
    Err(_) => return false
  }
  if !certificate_box_bits_equal(image, certificate.image) {
    return false
  }
  let mut disjoint = false
  for i = 0; i < certificate.box.length(); i = i + 1 {
    match interval_intersection(certificate.box.values[i], image.values[i]) {
      None => disjoint = true
      Some(_) => ()
    }
  }
  if !disjoint {
    return false
  }
  certificate.summary ==
  contradiction_summary(certificate.box, certificate.image)
}

///|
/// Minimal trusted certificate verifier.
///
/// It performs only bitwise input checks, interval arithmetic, and comparisons:
/// no inflation loop, backend selection, Neumann estimate, or fallback path.
/// For acceptance it recomputes the candidate endpoint bound and replays one
/// fixed naive Krawczyk inclusion on the certificate's proof box. For
/// refutation it recomputes the interval residual lower bound and requires
/// `d_lower > threshold`. The legacy contradiction form is replayed only as a
/// box-exclusion witness; it is not a candidate judgment.
///
/// Honest trust boundary: this verifier is only as sound as the interval
/// arithmetic and the fixed Krawczyk formula it invokes. It minimizes the TCB
/// relative to the full verdict engine; it does not eliminate that TCB.
pub fn verify_certificate(
  certificate : CredibilityCertificate,
  matrix : Array[Array[Float]],
  rhs : Array[Float],
  candidate : Array[Float],
) -> Bool {
  match certificate {
    Acceptance(value) =>
      verify_acceptance_certificate(value, matrix, rhs, candidate)
    Refutation(value) =>
      verify_refutation_certificate(value, matrix, rhs, candidate)
    Contradiction(value) =>
      verify_contradiction_certificate(value, matrix, rhs, candidate)
  }
}
