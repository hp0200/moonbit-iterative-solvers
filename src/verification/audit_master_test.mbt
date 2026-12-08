///|
fn audit_master_rows() -> Array[String] {
  []
}

///|
test "audit master emits the complete evidence table" {
  let rows = audit_master_rows()
  assert_true(rows.length() > 0)
}
