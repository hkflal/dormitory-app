import { useRouter } from 'next/router';
import Head from 'next/head';
import Link from 'next/link';
import '../styles/globals.css';

function MyApp({ Component, pageProps }) {
  const router = useRouter();
  const isV2Route = router.pathname === '/' || router.pathname.startsWith('/v2');

  return (
    <>
      <Head>
        <meta name="viewport" content="width=device-width, initial-scale=1" />
      </Head>
      {isV2Route ? <Component {...pageProps} /> : <main style={{ fontFamily: 'system-ui, sans-serif', margin: '80px auto', maxWidth: 620, padding: 24 }}><h1>Legacy route is disabled in the v2 preview</h1><p>此 v2 分支只會使用隔離的 Supabase 資料庫；legacy Firebase 畫面保留於原本 main 作為唯讀參考。</p><Link href="/">前往 v2 預覽</Link></main>}
    </>
  );
}

export default MyApp; 
