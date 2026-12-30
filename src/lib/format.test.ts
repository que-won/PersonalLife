import { describe, expect, it } from 'vitest'
import { formatCurrency } from './format'

describe('formatCurrency', () => {
  it('formats USD values', () => {
    expect(formatCurrency(1250, 'USD')).toBe('$1,250.00')
  })

  it('formats LRD values', () => {
    expect(formatCurrency(1250, 'LRD')).toContain('1,250')
  })
})
