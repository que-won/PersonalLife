import { describe, expect, it } from 'vitest'
import { formatCurrency } from './format'
import { getPeriodDates } from './finance'

describe('formatCurrency', () => {
  it('formats USD values', () => {
    expect(formatCurrency(1250, 'USD')).toBe('$1,250.00')
  })

  it('formats LRD values', () => {
    expect(formatCurrency(1250, 'LRD')).toContain('1,250')
  })

  it('formats decimal values returned as strings from Postgres', () => {
    expect(formatCurrency('23.45', 'USD')).toBe('$23.45')
  })

  it('rejects invalid monetary values', () => {
    expect(() => formatCurrency('not-money')).toThrow('finite number')
  })
})

describe('getPeriodDates', () => {
  it('returns a Monday-starting current week', () => {
    expect(getPeriodDates('week', '', '', new Date('2026-12-31T12:00:00Z'))).toEqual({
      start: '2026-12-28',
      end: '2026-12-31',
    })
  })

  it('does not invent missing custom range bounds', () => {
    expect(getPeriodDates('custom', '', '2026-12-31', new Date('2026-12-31T12:00:00Z'))).toEqual({
      start: null,
      end: '2026-12-31',
    })
  })
})
