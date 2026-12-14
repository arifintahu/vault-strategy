import { useEffect, useRef, type ReactNode } from 'react';
import { X } from 'lucide-react';
import clsx from 'clsx';

interface SheetProps {
  open: boolean;
  onClose: () => void;
  title: string;
  description?: ReactNode;
  /** Small centred dialog instead of a bottom sheet / side drawer. */
  centered?: boolean;
  children: ReactNode;
}

/** Native modal dialog: focus trap, Esc to close and inert background come from the browser. */
export function Sheet({ open, onClose, title, description, centered, children }: SheetProps) {
  const ref = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    if (open && !dialog.open) dialog.showModal();
    if (!open && dialog.open) dialog.close();
  }, [open]);

  return (
    <dialog
      ref={ref}
      className={clsx('sheet', centered && 'centered')}
      aria-labelledby="sheet-title"
      onClose={onClose}
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose(); // backdrop click
      }}
    >
      <div className="flex max-h-[inherit] flex-col">
        <header className="flex items-start justify-between gap-4 border-b border-line px-5 pt-5 pb-4">
          <div>
            <h2 id="sheet-title" className="text-lg font-bold">
              {title}
            </h2>
            {description && <div className="mt-0.5 text-sm text-steel">{description}</div>}
          </div>
          <button type="button" className="btn -mt-1 -mr-2 min-w-11 border-transparent px-0" onClick={onClose} aria-label="Close">
            <X className="size-5" aria-hidden />
          </button>
        </header>
        <div className="overflow-y-auto px-5 pt-4 pb-[max(1.25rem,env(safe-area-inset-bottom))]">{children}</div>
      </div>
    </dialog>
  );
}
