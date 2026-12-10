## UCP conformance: failed (exit 1)

Server `http://localhost:8183`, suite `all`, [conformance@d4c1f17](https://github.com/Universal-Commerce-Protocol/conformance/tree/d4c1f174ae0c3a599502f8e0a969509600b490af)

| Executed | Passed | Failures | Errors | Skipped |
|---:|---:|---:|---:|---:|
| 115 | 87 | 3 | 0 | 22 |

### Failing tests
- FAIL: test_idempotency_complete (shopping.checkout.idempotency_test.IdempotencyTest.test_idempotency_complete)
- FAIL: test_idempotency_create (shopping.checkout.idempotency_test.IdempotencyTest.test_idempotency_create)
- FAIL: test_idempotency_update (shopping.checkout.idempotency_test.IdempotencyTest.test_idempotency_update)

### Spec rules
- catalog at f2626c28: 507 rules, 211 testable, 98 of them MUST or MUST NOT
- 97 tests cite 43 rules; 28 of the 98 testable MUST and MUST NOT rules are fully checked by a test (29%), 12 more only in part, 58 have no test
- results against http://localhost:8183: 16 of the 34 testable MUST and MUST NOT rules with a test passed, 6 passed in part, 0 failed, 12 weren't run, 6 don't apply to the version the server implements
- the 12 MUST and MUST NOT rules that weren't run, by reason: not exercised 4, capability not advertised 8
- upgrade list: 0 rules (0 MUST or MUST NOT) failed or lack a trigger
