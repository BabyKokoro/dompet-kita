// Dompet Kita · Edge Function "kirim-notif"
// Dipanggil pg_cron setiap 5 menit. Mengirim pengingat tagihan yang sudah waktunya lewat Web Push.
// Isi notifikasi hanya teks umum ("Ada 2 tagihan besok"); nominal dan nama tagihan tidak pernah dikirim ke server.
// Tanpa pustaka tambahan: enkripsi Web Push (RFC 8291) dan VAPID (RFC 8292) memakai Web Crypto bawaan.

const enc = new TextEncoder();

function b64url(buf: ArrayBuffer | Uint8Array): string {
  const b = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
  let s = "";
  for (let i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function dariB64url(s: string): Uint8Array {
  const t = s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4);
  const bin = atob(t), out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
function gabung(...bagian: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(bagian.reduce((a, b) => a + b.length, 0));
  let i = 0;
  for (const b of bagian){ out.set(b, i); i += b.length; }
  return out;
}

/* ---------- VAPID (RFC 8292) ---------- */
export async function buatVapid(): Promise<{publik: string, privat: JsonWebKey}> {
  const k = await crypto.subtle.generateKey({name: "ECDSA", namedCurve: "P-256"}, true, ["sign", "verify"]) as CryptoKeyPair;
  return {publik: b64url(await crypto.subtle.exportKey("raw", k.publicKey)), privat: await crypto.subtle.exportKey("jwk", k.privateKey)};
}
async function headerVapid(endpoint: string, vapid: {publik: string, privat: JsonWebKey}): Promise<string> {
  const aud = new URL(endpoint).origin;
  const kepala = b64url(enc.encode(JSON.stringify({typ: "JWT", alg: "ES256"})));
  const isi = b64url(enc.encode(JSON.stringify({aud, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: "https://babykokoro.github.io/dompet-kita/"})));
  const kunci = await crypto.subtle.importKey("jwk", vapid.privat, {name: "ECDSA", namedCurve: "P-256"}, false, ["sign"]);
  const ttd = await crypto.subtle.sign({name: "ECDSA", hash: "SHA-256"}, kunci, enc.encode(kepala + "." + isi));
  return "vapid t=" + kepala + "." + isi + "." + b64url(ttd) + ", k=" + vapid.publik;
}

/* ---------- Enkripsi isi pesan aes128gcm (RFC 8291 + RFC 8188) ---------- */
async function hkdf(salt: Uint8Array, ikm: Uint8Array, info: Uint8Array, panjang: number): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", ikm, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({name: "HKDF", hash: "SHA-256", salt, info}, k, panjang * 8));
}
export async function enkripsiPesan(teks: string, p256dh: string, auth: string, uji?: {salt: Uint8Array, kunci: CryptoKeyPair}): Promise<Uint8Array> {
  const uaPublik = dariB64url(p256dh), rahasiaAuth = dariB64url(auth);
  const as = uji ? uji.kunci : await crypto.subtle.generateKey({name: "ECDH", namedCurve: "P-256"}, true, ["deriveBits"]) as CryptoKeyPair;
  const asPublik = new Uint8Array(await crypto.subtle.exportKey("raw", as.publicKey));
  const uaKunci = await crypto.subtle.importKey("raw", uaPublik, {name: "ECDH", namedCurve: "P-256"}, false, []);
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({name: "ECDH", public: uaKunci}, as.privateKey, 256));
  const ikm = await hkdf(rahasiaAuth, ecdh, gabung(enc.encode("WebPush: info\0"), uaPublik, asPublik), 32);
  const salt = uji ? uji.salt : crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(salt, ikm, enc.encode("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(salt, ikm, enc.encode("Content-Encoding: nonce\0"), 12);
  const kunciAes = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["encrypt"]);
  const sandi = new Uint8Array(await crypto.subtle.encrypt({name: "AES-GCM", iv: nonce}, kunciAes, gabung(enc.encode(teks), new Uint8Array([2]))));
  const kepala = new Uint8Array(21);
  kepala.set(salt, 0);
  new DataView(kepala.buffer).setUint32(16, 4096);
  kepala[20] = asPublik.length;
  return gabung(kepala, asPublik, sandi);
}
export async function kirimPush(l: {endpoint: string, p256dh: string, auth: string}, pesan: object, vapid: {publik: string, privat: JsonWebKey}, fetchFn = fetch): Promise<number> {
  const badan = await enkripsiPesan(JSON.stringify(pesan), l.p256dh, l.auth);
  const r = await fetchFn(l.endpoint, {method: "POST", headers: {
    "Authorization": await headerVapid(l.endpoint, vapid), "Content-Encoding": "aes128gcm",
    "Content-Type": "application/octet-stream", "TTL": "86400", "Urgency": "normal"}, body: badan});
  return r.status;
}

/* ---------- Pembatas laju sederhana per instance (3.0.1) ---------- */
// Pemanggil sah: pg_cron tiap 5 menit + pemicu pesan obrolan. 30 permintaan per menit sudah sangat longgar.
const BATAS_PER_MENIT = 30;
let jendelaMulai = 0, jumlahJendela = 0;
export function lewatBatas(sekarang = Date.now()): boolean {
  if (sekarang - jendelaMulai >= 60000){ jendelaMulai = sekarang; jumlahJendela = 0; }
  jumlahJendela++;
  return jumlahJendela > BATAS_PER_MENIT;
}

/* ---------- Penanganan permintaan ---------- */
export async function tangani(req: Request, supabaseUrl: string, fetchFn = fetch): Promise<Response> {
  const json = (v: unknown, s = 200, h: Record<string, string> = {}) =>
    new Response(JSON.stringify(v), {status: s, headers: Object.assign({"Content-Type": "application/json", "Cache-Control": "no-store"}, h)});
  const rahasia = req.headers.get("x-rahasia-cron") || "";
  const apikey = req.headers.get("apikey") || "";
  if (req.method !== "POST" || !rahasia || !apikey) return json({ok: true, pesan: "Dompet Kita: kirim-notif siap."});
  if (lewatBatas()) return json({ok: false, pesan: "Terlalu sering."}, 429, {"Retry-After": "60"});
  // rahasia cron selalu 64 huruf heksadesimal; yang lain langsung ditolak tanpa menyentuh database
  if (!/^[0-9a-f]{64}$/.test(rahasia) || apikey.length > 300) return json({ok: false, pesan: "Tidak diizinkan."}, 401);
  const rpc = async (nama: string, arg: object) => {
    const r = await fetchFn(supabaseUrl + "/rest/v1/rpc/" + nama, {method: "POST", headers: {"apikey": apikey, "Content-Type": "application/json"}, body: JSON.stringify(arg)});
    const t = await r.text();
    if (!r.ok) throw new Error(nama + ": " + r.status + " " + t);
    return t ? JSON.parse(t) : null;
  };
  try {
    const data = await rpc("notif_ambil", {p_rahasia: rahasia});
    let vapid = data.vapid;
    if (!vapid){
      vapid = await buatVapid();
      await rpc("notif_simpan_vapid", {p_rahasia: rahasia, p_publik: vapid.publik, p_privat: vapid.privat});
      vapid = (await rpc("notif_ambil", {p_rahasia: rahasia, p_hanya_kunci: true})).vapid;
    }
    let terkirim = 0, gagal = 0;
    const hilang: string[] = [];
    for (const n of data.kirim || []){
      try {
        const st = await kirimPush(n, {judul: n.judul, isi: n.isi, tag: n.tag || "dompet-kita"}, vapid, fetchFn);
        if (st >= 200 && st < 300) terkirim++;
        else { gagal++; if (st === 404 || st === 410) hilang.push(n.langganan_id); }
      } catch(_e){ gagal++; }
    }
    if (hilang.length) await rpc("notif_hapus_langganan", {p_rahasia: rahasia, p_ids: [...new Set(hilang)]});
    return json({ok: true, terkirim, gagal, dihapus: hilang.length});
  } catch(e){
    // detail kesalahan hanya masuk log Supabase, tidak dikirim balik ke pemanggil
    console.error("kirim-notif:", e);
    const ditolak = /Tidak diizinkan/.test(String(e && (e as Error).message || e));
    return json({ok: false, pesan: ditolak ? "Tidak diizinkan." : "Gagal mengirim notifikasi."}, ditolak ? 401 : 500);
  }
}

Deno.serve((req: Request) => tangani(req, Deno.env.get("SUPABASE_URL") || ""));
