import { Star } from 'lucide-react';
import { native } from './bridge';

// Brand shapes from Simple Icons (CC0). Addresses live in host/Links.cs.
export const accounts = [
  { id: 'keenDiscord', brand: 'discord', name: 'Discord', handle: 'The Hive', ar: 'ادخل السيرفر', en: 'Join the server',
    arNote: 'اسأل عن برق وبلّغ عن مشكلة', enNote: 'Ask about Barq or report a problem',
    path: 'M20.317 4.3698a19.7913 19.7913 0 00-4.8851-1.5152.0741.0741 0 00-.0785.0371c-.211.3753-.4447.8648-.6083 1.2495-1.8447-.2762-3.68-.2762-5.4868 0-.1636-.3933-.4058-.8742-.6177-1.2495a.077.077 0 00-.0785-.037 19.7363 19.7363 0 00-4.8852 1.515.0699.0699 0 00-.0321.0277C.5334 9.0458-.319 13.5799.0992 18.0578a.0824.0824 0 00.0312.0561c2.0528 1.5076 4.0413 2.4228 5.9929 3.0294a.0777.0777 0 00.0842-.0276c.4616-.6304.8731-1.2952 1.226-1.9942a.076.076 0 00-.0416-.1057c-.6528-.2476-1.2743-.5495-1.8722-.8923a.077.077 0 01-.0076-.1277c.1258-.0943.2517-.1923.3718-.2914a.0743.0743 0 01.0776-.0105c3.9278 1.7933 8.18 1.7933 12.0614 0a.0739.0739 0 01.0785.0095c.1202.099.246.1981.3728.2924a.077.077 0 01-.0066.1276 12.2986 12.2986 0 01-1.873.8914.0766.0766 0 00-.0407.1067c.3604.698.7719 1.3628 1.225 1.9932a.076.076 0 00.0842.0286c1.961-.6067 3.9495-1.5219 6.0023-3.0294a.077.077 0 00.0313-.0552c.5004-5.177-.8382-9.6739-3.5485-13.6604a.061.061 0 00-.0312-.0286zM8.02 15.3312c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9555-2.4189 2.157-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.9555 2.4189-2.1569 2.4189zm7.9748 0c-1.1825 0-2.1569-1.0857-2.1569-2.419 0-1.3332.9554-2.4189 2.1569-2.4189 1.2108 0 2.1757 1.0952 2.1568 2.419 0 1.3332-.946 2.4189-2.1568 2.4189Z' },
  { id: 'keenTiktok', brand: 'tiktok', name: 'TikTok', handle: '@ikeen0x', ar: 'تابعني', en: 'Follow',
    arNote: 'بثوث مباشرة ومقاطع', enNote: 'Live streams and clips',
    path: 'M12.525.02c1.31-.02 2.61-.01 3.91-.02.08 1.53.63 3.09 1.75 4.17 1.12 1.11 2.7 1.62 4.24 1.79v4.03c-1.44-.05-2.89-.35-4.2-.97-.57-.26-1.1-.59-1.62-.93-.01 2.92.01 5.84-.02 8.75-.08 1.4-.54 2.79-1.35 3.94-1.31 1.92-3.58 3.17-5.91 3.21-1.43.08-2.86-.31-4.08-1.03-2.02-1.19-3.44-3.37-3.65-5.71-.02-.5-.03-1-.01-1.49.18-1.9 1.12-3.72 2.58-4.96 1.66-1.44 3.98-2.13 6.15-1.72.02 1.48-.04 2.96-.04 4.44-.99-.32-2.15-.23-3.02.37-.63.41-1.11 1.04-1.36 1.75-.21.51-.15 1.07-.14 1.61.24 1.64 1.82 3.02 3.5 2.87 1.12-.01 2.19-.66 2.77-1.61.19-.33.4-.67.41-1.06.1-1.79.06-3.57.07-5.36.01-4.03-.01-8.05.02-12.07z' },
  { id: 'keenX', brand: 'x', name: 'X', handle: '@ikeen__', ar: 'تابعني', en: 'Follow',
    arNote: 'حسابي في تويتر', enNote: 'My account on X (Twitter)',
    path: 'M14.234 10.162 22.977 0h-2.072l-7.591 8.824L7.251 0H.258l9.168 13.343L.258 24H2.33l8.016-9.318L16.749 24h6.993zm-2.837 3.299-.929-1.329L3.076 1.56h3.182l5.965 8.532.929 1.329 7.754 11.09h-3.182z' },
];

export const BrandIcon = ({ path, size }: { path: string; size: number }) =>
  <svg viewBox="0 0 24 24" width={size} height={size} fill="currentColor" aria-hidden="true"><path d={path} /></svg>;

export function SocialCards({ rtl, launch }: { rtl: boolean; launch: (id: string) => void }) {
  return <>
    <div className="social-cards">
      {accounts.map(({ id, brand, name, handle, ar, en, arNote, enNote, path }) =>
        <button key={id} type="button" className="social-card" data-brand={brand} onClick={() => launch(id)}>
          <i><BrandIcon path={path} size={26} /></i>
          <strong><bdi dir="ltr">{name}</bdi></strong>
          <bdi dir="ltr" className="social-handle">{handle}</bdi>
          <small>{rtl ? arNote : enNote}</small>
          <b>{rtl ? ar : en}</b>
        </button>)}
    </div>
    <div className="social-support">
      <p><strong>{rtl ? 'برق مجاني ومفتوح المصدر' : 'Barq is free and open source'}</strong>
        <small>{rtl ? 'أفضل دعم له: نجمة على GitHub، وتعلّم أصحابك عنه.' : 'The best support is a star on GitHub and telling your friends.'}</small></p>
      <button type="button" className="primary" onClick={() => launch('barq')}><Star size={17} aria-hidden="true" />{rtl ? 'حط نجمة' : 'Add a star'}</button>
    </div>
  </>;
}

export function SidebarSocial({ rtl }: { rtl: boolean }) {
  return <div className="sidebar-social" role="group" aria-label={rtl ? 'حسابات Keen' : 'Keen online'}>
    {accounts.map(({ id, brand, name, handle, path }) =>
      <button key={id} type="button" data-brand={brand} title={name + ' · ' + handle} aria-label={name + ' ' + handle}
        onClick={() => void native('ownerLink', id).catch(() => {})}><BrandIcon path={path} size={17} /></button>)}
  </div>;
}
