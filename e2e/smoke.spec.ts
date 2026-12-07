import { expect, test } from '@playwright/test';

const CUSTOMER_URL = process.env.E2E_CUSTOMER_URL ?? 'http://localhost:3000';
const API_URL = process.env.E2E_API_URL ?? 'http://localhost:4000';

test('customer home renders the brand', async ({ page }) => {
  await page.goto(CUSTOMER_URL);
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Rent a scooter');
});

test('api health is ok', async ({ request }) => {
  const res = await request.get(`${API_URL}/health?deep=1`);
  expect(res.ok()).toBeTruthy();
  expect(await res.json()).toMatchObject({ status: 'ok', checks: { database: 'ok' } });
});
