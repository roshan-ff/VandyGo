export default function AdminHome() {
  return (
    <main className="mx-auto flex max-w-xl flex-col gap-4 px-5 py-16">
      <p className="text-sm font-semibold uppercase tracking-wide text-brand">VandyGo Admin</p>
      <h1 className="text-2xl font-bold">Operations console</h1>
      <p className="text-muted-foreground">
        Restricted. Sign-in with two-factor authentication arrives in M1.
      </p>
    </main>
  );
}
