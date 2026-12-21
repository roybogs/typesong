//! Loads the shared contract cases in Tests/contract (at the repo root), which the Mac host's tests run too.
//! Test builds only.

use serde_json::Value;

/// One contract file, with its helpers expanded.
pub fn load(name: &str) -> Value {
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/contract").join(name);
    let text = std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{}: {e}", path.display()));
    expand(serde_json::from_str(&text).unwrap_or_else(|e| panic!("{name}: {e}")))
}

/// A non-empty list of cases.
pub fn list(file: &Value, key: &str) -> Vec<Value> {
    let cases = file[key].as_array().cloned().unwrap_or_default();
    assert!(!cases.is_empty(), "no {key} cases");
    cases
}

/// The events match, in order.
pub fn same(got: &[Value], want: &Value, name: &str) {
    let want = want.as_array().cloned().unwrap_or_default();
    assert_eq!(got, want.as_slice(), "{name}");
}

/// {"$repeat": s, "times": n} is s n times; {"$list": x, "times": n} is n copies of x.
fn expand(v: Value) -> Value {
    match v {
        Value::Object(m) => {
            let n = m.get("times").and_then(Value::as_u64).unwrap_or(0) as usize;
            if m.len() == 2 {
                if let Some(s) = m.get("$repeat").and_then(Value::as_str) {
                    return Value::String(s.repeat(n));
                }
                if let Some(item) = m.get("$list") {
                    return Value::Array(vec![expand(item.clone()); n]);
                }
            }
            Value::Object(m.into_iter().map(|(k, v)| (k, expand(v))).collect())
        }
        Value::Array(a) => Value::Array(a.into_iter().map(expand).collect()),
        other => other,
    }
}
