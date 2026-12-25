import type { ReactNode } from 'react';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

export function Confirm({ open, rtl, title, text, action, danger, children, onClose, onConfirm }: {
  open: boolean; rtl: boolean; title: string; text: string; action: string; danger?: boolean; children?: ReactNode; onClose: () => void; onConfirm: () => void;
}) {
  return <AlertDialog open={open} onOpenChange={next => { if (!next) onClose(); }}>
    <AlertDialogContent dir={rtl ? 'rtl' : 'ltr'} className="care-dialog">
      <AlertDialogHeader><AlertDialogTitle>{title}</AlertDialogTitle><AlertDialogDescription>{text}</AlertDialogDescription></AlertDialogHeader>
      {children}
      <AlertDialogFooter><AlertDialogCancel>{rtl ? 'إلغاء' : 'Cancel'}</AlertDialogCancel>
        <AlertDialogAction data-danger={danger || undefined} onClick={onConfirm}>{action}</AlertDialogAction></AlertDialogFooter>
    </AlertDialogContent>
  </AlertDialog>;
}
