import { Button } from '@vandygo/ui';

const highlights = [
  { title: 'Verified local shops', body: 'Every shop is checked by our team before it can list.' },
  { title: 'Real availability', body: 'See what is actually free for your dates. No phone tag.' },
  { title: 'Full price up front', body: 'Rent, deposit and km limits shown before you book.' },
];

export default function HomePage() {
  return (
    <main className="mx-auto flex max-w-3xl flex-col gap-10 px-5 py-16">
      <header className="flex flex-col gap-4">
        <p className="text-sm font-semibold uppercase tracking-wide text-brand">
          VandyGo · Pondicherry
        </p>
        <h1 className="text-4xl font-bold leading-tight">
          Rent a scooter, bike or car from trusted local shops.
        </h1>
        <p className="text-lg text-muted-foreground">
          Compare prices and book in minutes. Launching soon in Pondicherry.
        </p>
        <div>
          <Button disabled aria-describedby="soon">
            Search vehicles
          </Button>
          <span id="soon" className="ml-3 text-sm text-muted-foreground">
            Coming soon
          </span>
        </div>
      </header>
      <ul className="grid gap-4 sm:grid-cols-3">
        {highlights.map((h) => (
          <li key={h.title} className="rounded-card border border-border bg-surface p-4">
            <h2 className="font-semibold">{h.title}</h2>
            <p className="mt-1 text-sm text-muted-foreground">{h.body}</p>
          </li>
        ))}
      </ul>
      <footer className="text-sm text-muted-foreground">
        Own a rental shop?{' '}
        <a className="text-brand underline" href="https://owners.vandygo.com">
          List with VandyGo
        </a>
      </footer>
    </main>
  );
}
