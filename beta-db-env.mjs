// Optional raw password for the closed-beta pooler; never log connection credentials.
if (process.env.DB_PASSWORD !== undefined) {
  const password = process.env.DB_PASSWORD;
  if (!password || password.trim() !== password || /\s/.test(password)) {
    throw new Error('DB_PASSWORD is empty or contains whitespace');
  }
  const url = new URL('postgresql://ms_beta_login.vwttoqjfyenotwtlfdti@aws-0-eu-west-2.pooler.supabase.com:5432/postgres?sslmode=verify-full');
  url.password = password;
  process.env.DATABASE_URL = url.href;
  console.log('Database configuration: separate password, verified TLS');
}
