///|
fn ac_value(seed : Int32, index : Int32, modulus : Int32) -> Int32 {
  let mixed = (seed * 41 + index * 97 + index * index * 17) % modulus
  if mixed < 0 {
    mixed + modulus
  } else {
    mixed
  }
}

///|
fn ac_leaf_center(seed : Int32, case_index : Int32, slot : Int32) -> Float {
  if slot == 3 {
    let safe_values : Array[Float] = [2.5, 3.0, -2.5, -3.0]
    safe_values[ac_value(seed, case_index * 23 + slot, safe_values.length())]
  } else {
    let values : Array[Float] = [-1.6, -1.0, -0.4, 0.4, 1.0, 1.6]
    values[ac_value(seed, case_index * 23 + slot, values.length())]
  }
}

///|
fn ac_leaf_coeffs(
  seed : Int32,
  case_index : Int32,
  slot : Int32,
  pool_size : Int32,
) -> Array[Float] {
  let result : Array[Float] = Array::make(pool_size, 0.0)
  if slot == 3 {
    let safe_values : Array[Float] = [0.0, 0.0, 0.0, 0.0, 0.0]
    for i = 0; i < pool_size; i = i + 1 {
      result[i] = safe_values[ac_value(
          seed,
          case_index * 31 + slot * 13 + i * 5,
          safe_values.length(),
        )]
    }
  } else {
    let values : Array[Float] = [
      -0.4, -0.3, -0.2, -0.1, 0.0, 0.1, 0.2, 0.3, 0.4,
    ]
    for i = 0; i < pool_size; i = i + 1 {
      result[i] = values[ac_value(
          seed,
          case_index * 31 + slot * 13 + i * 5,
          values.length(),
        )]
    }
  }
  result
}

///|
fn ac_epsilon_value(
  seed : Int32,
  case_index : Int32,
  sample_index : Int32,
  symbol_index : Int32,
) -> Float {
  let values : Array[Float] = [
    -1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0,
  ]
  values[ac_value(
    seed,
    case_index * 211 + sample_index * 17 + symbol_index * 5,
    values.length(),
  )]
}

///|
fn ac_form_or_abort(
  result : Result[@verification.AffineForm, @verification.IntervalError],
) -> @verification.AffineForm {
  match result {
    Ok(value) => value
    Err(_) => abort("chain affine operation failed")
  }
}

///|
fn ac_interval_or_abort(
  result : Result[@verification.Interval, @verification.IntervalError],
) -> @verification.Interval {
  match result {
    Ok(value) => value
    Err(_) => abort("chain interval operation failed")
  }
}

///|
fn ac_concrete(form : @verification.AffineForm) -> @verification.Interval {
  match form.concrete() {
    Ok(value) => value
    Err(_) => abort("chain concretization failed")
  }
}

///|
fn ac_affine_add(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
) -> @verification.AffineForm {
  ac_form_or_abort(left.add(right))
}

///|
fn ac_affine_sub(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
) -> @verification.AffineForm {
  ac_form_or_abort(left.sub(right))
}

///|
fn ac_affine_mul(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  new_symbol_start : Int32,
) -> @verification.AffineForm {
  ac_form_or_abort(left.mul(right, new_symbol_start))
}

///|
fn ac_affine_div(
  left : @verification.AffineForm,
  right : @verification.AffineForm,
  new_symbol_start : Int32,
) -> @verification.AffineForm {
  ac_form_or_abort(left.div(right, new_symbol_start))
}

///|
fn ac_interval_add(
  left : @verification.Interval,
  right : @verification.Interval,
) -> @verification.Interval {
  ac_interval_or_abort(left.add(right))
}

///|
fn ac_interval_sub(
  left : @verification.Interval,
  right : @verification.Interval,
) -> @verification.Interval {
  ac_interval_or_abort(left.sub(right))
}

///|
fn ac_interval_mul(
  left : @verification.Interval,
  right : @verification.Interval,
) -> @verification.Interval {
  ac_interval_or_abort(left.mul(right))
}

///|
fn ac_interval_div(
  left : @verification.Interval,
  right : @verification.Interval,
) -> @verification.Interval {
  ac_interval_or_abort(left.div(right))
}

///|
fn ac_width(interval : @verification.Interval) -> Double {
  interval.upper.to_double() - interval.lower.to_double()
}

///|
fn ac_safe_divisor_index() -> Int32 {
  3
}

///|
fn ac_chain_truth(operation : Int32, left : Double, right : Double) -> Double {
  if operation == 0 {
    left + right
  } else if operation == 1 {
    left - right
  } else if operation == 2 {
    left * right
  } else {
    left / right
  }
}

///|
fn ac_median_ratio(values : Array[Double]) -> Double {
  let sorted : Array[Double] = Array::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    sorted[i] = values[i]
  }
  for i = 0; i < sorted.length(); i = i + 1 {
    let mut minimum = i
    for j = i + 1; j < sorted.length(); j = j + 1 {
      if sorted[j] < sorted[minimum] {
        minimum = j
      }
    }
    let temporary = sorted[i]
    sorted[i] = sorted[minimum]
    sorted[minimum] = temporary
  }
  let middle = sorted.length() / 2
  if sorted.length() % 2 == 1 {
    sorted[middle]
  } else {
    (sorted[middle - 1] + sorted[middle]) * 0.5
  }
}

///|
priv struct AcChainSummary {
  chain_count : Int32
  samples_checked : Int32
  containment_violations : Int32
  width_violations : Int32
  raw_width_misses : Int32
  max_width_relative_excess : Double
  median_ratio : Double
  operation_counts : Array[Int32]
}

///|
fn ac_run_chain_corpus(emit : Bool) -> AcChainSummary {
  let seed : Int32 = 20261210
  let chain_count : Int32 = 200
  let pool_size : Int32 = 4
  let samples_per_chain : Int32 = 12
  let max_nodes : Int32 = 12
  let mut containment_violations : Int32 = 0
  let mut raw_boundary_misses : Int32 = 0
  let mut maximum_boundary_miss : Double = 0.0
  let mut width_violations : Int32 = 0
  let mut raw_width_misses : Int32 = 0
  let mut maximum_width_relative_excess : Double = 0.0
  let mut samples_checked : Int32 = 0
  let operation_counts : Array[Int32] = Array::make(4, 0)
  let ratios : Array[Double] = Array::make(chain_count, 0.0)
  for case_index = 0; case_index < chain_count; case_index = case_index + 1 {
    let initial_form = match @verification.AffineForm::new(0.0, []) {
      Ok(value) => value
      Err(_) => abort("initial affine form failed")
    }
    let forms : Array[@verification.AffineForm] = Array::make(
      max_nodes, initial_form,
    )
    let intervals : Array[@verification.Interval] = Array::make(
      max_nodes,
      @verification.Interval::new(0.0, 0.0),
    )
    let zero_values : Array[Double] = Array::make(samples_per_chain, 0.0)
    let values : Array[Array[Double]] = Array::make(max_nodes, zero_values)
    for slot = 0; slot < pool_size; slot = slot + 1 {
      let center = ac_leaf_center(seed, case_index, slot)
      let coeffs = ac_leaf_coeffs(seed, case_index, slot, pool_size)
      let form = match @verification.AffineForm::new(center, coeffs) {
        Ok(value) => value
        Err(_) => abort("chain leaf construction failed")
      }
      forms[slot] = form
      intervals[slot] = ac_concrete(form)
      let leaf_values : Array[Double] = Array::make(samples_per_chain, 0.0)
      for sample_index = 0
          sample_index < samples_per_chain
          sample_index = sample_index + 1 {
        let mut value = center.to_double()
        for symbol_index = 0
            symbol_index < pool_size
            symbol_index = symbol_index + 1 {
          value = value +
            coeffs[symbol_index].to_double() *
            ac_epsilon_value(seed, case_index, sample_index, symbol_index).to_double()
        }
        leaf_values[sample_index] = value
      }
      values[slot] = leaf_values
    }
    let depth = 4 + ac_value(seed, case_index * 11 + 3, 3)
    let mut node_count : Int32 = pool_size
    let mut active_pool_size : Int32 = pool_size
    for step = 0; step < depth; step = step + 1 {
      let operation = (case_index + step) % 4
      operation_counts[operation] = operation_counts[operation] + 1
      let left_index = node_count - 1
      let mut right_index = ac_value(seed, case_index * 47 + step * 13 + 2, 3)
      if operation == 3 {
        right_index = ac_safe_divisor_index()
      }
      let left_form = forms[left_index]
      let right_form = forms[right_index]
      let result_form = if operation == 0 {
        ac_affine_add(left_form, right_form)
      } else if operation == 1 {
        ac_affine_sub(left_form, right_form)
      } else if operation == 2 {
        ac_affine_mul(left_form, right_form, active_pool_size)
      } else {
        ac_affine_div(left_form, right_form, active_pool_size)
      }
      let left_interval = intervals[left_index]
      let right_interval = intervals[right_index]
      let result_interval = if operation == 0 {
        ac_interval_add(left_interval, right_interval)
      } else if operation == 1 {
        ac_interval_sub(left_interval, right_interval)
      } else if operation == 2 {
        ac_interval_mul(left_interval, right_interval)
      } else {
        ac_interval_div(left_interval, right_interval)
      }
      let left_values = values[left_index]
      let right_values = values[right_index]
      let result_values : Array[Double] = Array::make(samples_per_chain, 0.0)
      for sample_index = 0
          sample_index < samples_per_chain
          sample_index = sample_index + 1 {
        result_values[sample_index] = ac_chain_truth(
          operation,
          left_values[sample_index],
          right_values[sample_index],
        )
      }
      forms[node_count] = result_form
      intervals[node_count] = result_interval
      values[node_count] = result_values
      node_count = node_count + 1
      if operation >= 2 {
        active_pool_size = active_pool_size + 1
      }
    }
    let final_affine = ac_concrete(forms[node_count - 1])
    let final_naive = intervals[node_count - 1]
    let final_values = values[node_count - 1]
    for sample_index = 0
        sample_index < samples_per_chain
        sample_index = sample_index + 1 {
      let truth = final_values[sample_index]
      let lower_gap = final_affine.lower.to_double() - truth
      let upper_gap = truth - final_affine.upper.to_double()
      let boundary_miss = if lower_gap > upper_gap {
        lower_gap
      } else {
        upper_gap
      }
      if boundary_miss > 0.0 {
        raw_boundary_misses = raw_boundary_misses + 1
        if boundary_miss > maximum_boundary_miss {
          maximum_boundary_miss = boundary_miss
        }
      }
      let anchor = Double::max(
        Double::max(
          Double::abs(truth),
          Double::abs(final_affine.lower.to_double()),
        ),
        Double::max(Double::abs(final_affine.upper.to_double()), 1.0),
      )
      if boundary_miss > anchor * 1.0e-6 {
        containment_violations = containment_violations + 1
        if containment_violations <= 5 {
          println(
            "containment violation: case=\{case_index.to_string()} sample=\{sample_index.to_string()} truth=\{truth.to_string()} affine=[\{final_affine.lower.to_string()},\{final_affine.upper.to_string()}] naive=[\{final_naive.lower.to_string()},\{final_naive.upper.to_string()}]",
          )
        }
      }
      samples_checked = samples_checked + 1
    }
    let affine_width = ac_width(final_affine)
    let naive_width = ac_width(final_naive)
    let width_excess = affine_width - naive_width
    if width_excess > 0.0 {
      raw_width_misses = raw_width_misses + 1
      let relative_excess = if naive_width > 0.0 {
        width_excess / naive_width
      } else {
        2.0
      }
      if relative_excess > maximum_width_relative_excess {
        maximum_width_relative_excess = relative_excess
      }
    }
    if width_excess > naive_width * 1.0e-6 {
      width_violations = width_violations + 1
      if width_violations <= 10 {
        println(
          "width violation: case=\{case_index.to_string()} depth=\{depth.to_string()} affine=\{(affine_width).to_string()} naive=\{(naive_width).to_string()} relative=\{(width_excess / naive_width).to_string()} last_op=\{((case_index + depth - 1) % 4).to_string()}",
        )
      }
    }
    ratios[case_index] = if naive_width > 0.0 {
      affine_width / naive_width
    } else if affine_width == 0.0 {
      0.0
    } else {
      2.0
    }
  }
  let median_ratio = ac_median_ratio(ratios)
  if emit {
    println(
      "chain containment: chains=\{chain_count.to_string()} samples=\{samples_checked.to_string()} violations=\{containment_violations.to_string()} raw_boundary_misses=\{raw_boundary_misses.to_string()} max_boundary_miss=\{maximum_boundary_miss.to_string()}",
    )
    println(
      "chain width: chains=\{chain_count.to_string()} violations=\{width_violations.to_string()} raw_width_misses=\{raw_width_misses.to_string()} max_relative_excess=\{maximum_width_relative_excess.to_string()} median_ratio=\{median_ratio.to_string()}",
    )
    println(
      "chain ops: add=\{operation_counts[0].to_string()} sub=\{operation_counts[1].to_string()} mul=\{operation_counts[2].to_string()} div=\{operation_counts[3].to_string()}",
    )
  }
  {
    chain_count,
    samples_checked,
    containment_violations,
    width_violations,
    raw_width_misses,
    max_width_relative_excess: maximum_width_relative_excess,
    median_ratio,
    operation_counts,
  }
}

///|
test "affine chains contain sampled truths" {
  let summary = ac_run_chain_corpus(true)
  assert_true(summary.chain_count >= 200)
  assert_true(summary.samples_checked > summary.chain_count)
  assert_eq(summary.containment_violations, 0)
  assert_eq(summary.width_violations, 0)
  assert_true(summary.median_ratio < 1.0)
  assert_true(summary.operation_counts[0] > 0)
  assert_true(summary.operation_counts[1] > 0)
  assert_true(summary.operation_counts[2] > 0)
  assert_true(summary.operation_counts[3] > 0)
}

///|
test "affine deep self multiplication records width growth" {
  let center : Float = 1.4
  let coeffs : Array[Float] = [0.1, 0.05, 0.03, -0.02]
  let mut form = match @verification.AffineForm::new(center, coeffs) {
    Ok(value) => value
    Err(_) => abort("deep self-multiplication fixture failed")
  }
  let widths : Array[Double] = Array::make(7, 0.0)
  widths[0] = ac_width(ac_concrete(form))
  let mut active_pool_size : Int32 = coeffs.length()
  for step = 0; step < 6; step = step + 1 {
    form = ac_affine_mul(form, form, active_pool_size)
    active_pool_size = active_pool_size + 1
    widths[step + 1] = ac_width(ac_concrete(form))
  }
  let mut record = ""
  for i = 0; i < widths.length(); i = i + 1 {
    if i > 0 {
      record = record + ", "
    }
    record = record + widths[i].to_string()
  }
  println("deep self-mul widths: [\{record}]")
}
