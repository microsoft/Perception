export function validateCollectionConfig(value, now = new Date()) {
  if (!value || !['all', '30days', '90days', 'custom'].includes(value.historyMode) ||
      value.reconciliationDays !== 7 || typeof value.startDate !== 'string') {
    throw new Error('Invalid collection settings.');
  }
  if (value.historyMode === 'custom') {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value.startDate) ||
        !Number.isFinite(Date.parse(value.startDate)) ||
        new Date(value.startDate).toISOString().slice(0, 10) !== value.startDate ||
        value.startDate > now.toISOString().slice(0, 10)) {
      throw new Error('Invalid history start date. Choose a UTC date no later than today.');
    }
  }
  return {
    historyMode: value.historyMode,
    startDate: value.historyMode === 'custom' ? value.startDate : '',
    reconciliationDays: 7,
  };
}
