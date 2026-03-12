// @ts-expect-error Deno module import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

declare const Deno: any;

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Content-Type': 'application/json',
}

Deno.serve(async (req: any) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    // Admin client — uses service role, bypasses RLS
    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    // ── Verify caller is authenticated and is an admin ──────────────────────
    const authHeader = req.headers.get("Authorization") ?? "";
    const jwt = authHeader.replace("Bearer ", "").trim();

    if (!jwt) {
      return new Response(JSON.stringify({ error: "Missing authorization token." }), {
        headers: corsHeaders, status: 401,
      });
    }

    // Validate JWT using the admin client's getUser (works with anon key too)
    const { data: { user: caller }, error: callerErr } = await adminClient.auth.getUser(jwt);
    if (callerErr || !caller) {
      return new Response(JSON.stringify({ error: "Invalid or expired token. Please log in again." }), {
        headers: corsHeaders, status: 401,
      });
    }

    // Verify caller is admin
    const { data: callerProfile } = await adminClient
      .from('profiles')
      .select('role')
      .eq('id', caller.id)
      .single();

    if (callerProfile?.role !== 'admin') {
      return new Response(JSON.stringify({ error: "Admin access required to create staff." }), {
        headers: corsHeaders, status: 403,
      });
    }
    // ─────────────────────────────────────────────────────────────────────────

    const body = await req.json();
    const {
      email, password, full_name, role, gender,
      salary_type, basic_salary, employee_id,
      weekday_shift_id, saturday_shift_id,
      holiday_working_shift_id, shift_effective_from,
      date_of_joining, avatar_url,
    } = body;

    if (!email || !password || !full_name) {
      return new Response(JSON.stringify({ error: "email, password and full_name are required." }), {
        headers: corsHeaders, status: 400,
      });
    }

    // Create the Supabase Auth user (admin-only operation)
    const { data: created, error: createErr } = await adminClient.auth.admin.createUser({
      email: email.trim(),
      password: password.trim(),
      email_confirm: true, // Auto-confirm so they can log in immediately
    });

    if (createErr) {
      throw new Error(`Auth user creation failed: ${createErr.message}`);
    }

    const newUserId = created.user.id;
    console.log(`[CreateStaff] Auth user created: ${newUserId} (${email})`);

    // Upsert profile (trigger may already have created a skeleton row)
    const { error: profileErr } = await adminClient.from('profiles').upsert({
      id: newUserId,
      email: email.trim(),
      full_name: full_name.trim(),
      role: role ?? 'teacher',
      gender: gender ?? 'not_set',
      salary_type: salary_type ?? 'fixed',
      basic_salary: basic_salary ?? 0,
      employee_id: employee_id ?? null,
      weekday_shift_id: weekday_shift_id ?? null,
      saturday_shift_id: saturday_shift_id ?? null,
      holiday_working_shift_id: holiday_working_shift_id ?? null,
      shift_effective_from: shift_effective_from ?? null,
      date_of_joining: date_of_joining ?? null,
      avatar_url: avatar_url ?? null,
    }, { onConflict: 'id' });

    if (profileErr) {
      // Auth user was created — don't leave orphan. Best-effort delete.
      await adminClient.auth.admin.deleteUser(newUserId).catch(() => {});
      throw new Error(`Profile creation failed: ${profileErr.message}`);
    }

    console.log(`[CreateStaff] Profile upserted for ${newUserId}`);

    return new Response(JSON.stringify({ success: true, user_id: newUserId }), {
      headers: corsHeaders, status: 200,
    });

  } catch (err: any) {
    console.error("[CreateStaff] Error:", err?.message ?? err);
    return new Response(JSON.stringify({ success: false, error: err?.message ?? String(err) }), {
      headers: corsHeaders, status: 400,
    });
  }
});
