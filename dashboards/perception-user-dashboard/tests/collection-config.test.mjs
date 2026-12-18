import { test } from 'node:test';
import assert from 'node:assert/strict';
import { validateCollectionConfig } from '../collection-config.mjs';

test('accepts all-history, lookback, and valid custom date settings', () => {
  for (const historyMode of ['all', '30days', '90days']) {
    assert.deepEqual(validateCollectionConfig({ historyMode, startDate: 'irrelevant', reconciliationDays: 7 }),
      { historyMode, startDate: '', reconciliationDays: 7 });
  }
  const custom = { historyMode: 'custom', startDate: '2026-12-04', reconciliationDays: 7 };
  assert.deepEqual(validateCollectionConfig(custom, new Date('2026-12-04T00:00:00Z')), custom);
});
test('rejects invalid/future history dates, missing choices, and unsupported reconciliation intervals', () => {
  for (const startDate of ['', '2026-02-30', '12/01/2026', '2026-12-05']) {
    assert.throws(() => validateCollectionConfig({ historyMode: 'custom', startDate, reconciliationDays: 7 },
      new Date('2026-12-04T23:59:59Z')), /Invalid/);
  }
  assert.throws(() => validateCollectionConfig({ historyMode: '', startDate: '', reconciliationDays: 7 }), /Invalid/);
  assert.throws(() => validateCollectionConfig({ historyMode: 'all', startDate: '', reconciliationDays: 0 }), /Invalid/);
});
