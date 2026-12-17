// Uso: deno run supabase/functions/login-profesor/generar_pin_hash.ts <PIN>
const pin = Deno.args[0]?.trim();
if (!pin) {
  console.error("Uso: deno run generar_pin_hash.ts <PIN>");
  Deno.exit(1);
}

const iteraciones = 100_000;
const salt = crypto.getRandomValues(new Uint8Array(16));
const clave = await crypto.subtle.importKey(
  "raw",
  new TextEncoder().encode(pin),
  "PBKDF2",
  false,
  ["deriveBits"],
);
const bits = await crypto.subtle.deriveBits(
  { name: "PBKDF2", salt, iterations: iteraciones, hash: "SHA-256" },
  clave,
  256,
);

const toHex = (arr: Uint8Array) =>
  Array.from(arr).map((b) => b.toString(16).padStart(2, "0")).join("");

const hashFormateado = `pbkdf2_sha256$${iteraciones}$${toHex(salt)}$${toHex(new Uint8Array(bits))}`;
console.log(hashFormateado);
