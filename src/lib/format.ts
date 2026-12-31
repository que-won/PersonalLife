export function formatCurrency(amount: number | string, currency: 'USD' | 'LRD' = 'USD') {
  const numericAmount = typeof amount === 'number' ? amount : Number(amount)
  if (!Number.isFinite(numericAmount)) {
    throw new TypeError('Currency amount must be a finite number.')
  }
  return new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency,
    maximumFractionDigits: 2,
  }).format(numericAmount)
}
