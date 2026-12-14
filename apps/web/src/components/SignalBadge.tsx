import { ArrowDownRight, ArrowRight, ArrowUpRight } from 'lucide-react';
import clsx from 'clsx';
import type { Trend } from '@/lib/strategy';

const STYLES: Record<Trend, { icon: typeof ArrowUpRight; className: string }> = {
  up: { icon: ArrowUpRight, className: 'bg-bull-soft text-bull' },
  flat: { icon: ArrowRight, className: 'bg-sunken text-steel' },
  down: { icon: ArrowDownRight, className: 'bg-bear-soft text-bear' },
};

export function SignalBadge({ trend, label }: { trend: Trend; label: string }) {
  const { icon: Icon, className } = STYLES[trend];
  return (
    <span className={clsx('inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-sm font-semibold', className)}>
      <Icon className="size-4" aria-hidden />
      {label}
    </span>
  );
}
