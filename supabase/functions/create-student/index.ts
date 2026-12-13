import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
    const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const authHeader = req.headers.get('Authorization') || '';
    const caller = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
    const { data: { user } } = await caller.auth.getUser();
    if (!user) return new Response(JSON.stringify({ error: 'Кіру қажет.' }), { status: 401, headers: { ...cors, 'Content-Type': 'application/json' } });
    const admin = createClient(url, service);
    const { data: profile } = await admin.from('profiles').select('role').eq('id', user.id).single();
    if (profile?.role !== 'teacher') return new Response(JSON.stringify({ error: 'Тек мұғалім оқушы аккаунтын аша алады.' }), { status: 403, headers: { ...cors, 'Content-Type': 'application/json' } });
    const { email, full_name, password } = await req.json();
    if (!email || !full_name || !password || password.length < 8) return new Response(JSON.stringify({ error: 'Аты-жөні, email және кемінде 8 таңбалы құпиясөз қажет.' }), { status: 400, headers: { ...cors, 'Content-Type': 'application/json' } });
    const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { full_name } });
    if (error) throw error;
    await admin.from('profiles').upsert({ id: data.user.id, full_name, email, role: 'student' });
    return new Response(JSON.stringify({ id: data.user.id, email }), { headers: { ...cors, 'Content-Type': 'application/json' } });
  } catch (e) {
    return new Response(JSON.stringify({ error: e.message || 'Аккаунт ашу мүмкін болмады.' }), { status: 400, headers: { ...cors, 'Content-Type': 'application/json' } });
  }
});
