/** Vault dial: the same glyph as the favicon. */
export function BrandMark({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 32 32" className={className} aria-hidden>
      <rect width="32" height="32" rx="8" fill="#121826" />
      <circle cx="16" cy="16" r="9" fill="none" stroke="#F7931A" strokeWidth="2.5" />
      <path d="M16 7v4M16 21v4M7 16h4M21 16h4" stroke="#F7931A" strokeWidth="2.5" strokeLinecap="round" />
      <circle cx="16" cy="16" r="2.5" fill="#F7931A" />
    </svg>
  );
}
