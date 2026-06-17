const SIZE = 21;

// Deterministic so server and client render identically (no hydration drift).
function cellOn(r: number, c: number): boolean {
  const finders: [number, number][] = [
    [0, 0],
    [0, SIZE - 7],
    [SIZE - 7, 0],
  ];
  for (const [fr, fc] of finders) {
    if (r >= fr && r < fr + 7 && c >= fc && c < fc + 7) {
      const rr = r - fr;
      const cc = c - fc;
      const ring = rr === 0 || rr === 6 || cc === 0 || cc === 6;
      const core = rr >= 2 && rr <= 4 && cc >= 2 && cc <= 4;
      return ring || core;
    }
    // quiet separator band around each finder
    if (
      r >= fr - 1 &&
      r <= fr + 7 &&
      c >= fc - 1 &&
      c <= fc + 7
    ) {
      return false;
    }
  }
  return (r * 7 + c * 13 + ((r * c) % 5)) % 3 === 0;
}

const cells = Array.from({ length: SIZE * SIZE }, (_, idx) => {
  const r = Math.floor(idx / SIZE);
  const c = idx % SIZE;
  return cellOn(r, c);
});

interface QRMatrixProps {
  className?: string;
}

export function QRMatrix({ className = "" }: QRMatrixProps) {
  return (
    <div
      className={`grid aspect-square w-full ${className}`}
      style={{ gridTemplateColumns: `repeat(${SIZE}, 1fr)` }}
      aria-hidden="true"
    >
      {cells.map((on, i) => (
        <div
          key={i}
          className={`rounded-[1px] ${on ? "bg-foreground" : "bg-transparent"}`}
        />
      ))}
    </div>
  );
}
