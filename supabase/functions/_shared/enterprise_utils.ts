import { createClient } from 'supabase'

export const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

export interface EnterpriseResponse {
  status: 'success' | 'error';
  code: string;
  message: string;
  data?: any;
}

export function createEnterpriseResponse(
  status: 'success' | 'error',
  code: string,
  message: string,
  data?: any
): Response {
  const body: EnterpriseResponse = { status, code, message, data };
  return new Response(JSON.stringify(body), {
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    status: status === 'success' ? 200 : 400,
  });
}

function tryDecodeJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split('.');
    if (parts.length != 3) return null;

    const normalized = parts[1]
      .replace(/-/g, '+')
      .replace(/_/g, '/')
      .padRight(parts[1].length + ((4 - (parts[1].length % 4)) % 4), '=');

    return JSON.parse(atob(normalized)) as Record<string, unknown>;
  } catch (_) {
    return null;
  }
}

export async function validateAdmin(supabaseClient: any, authHeader = '') {
  const token = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!token) {
    throw new Error('Unauthorized: Authentication required');
  }

  const jwtPayload = tryDecodeJwtPayload(token);
  if (jwtPayload?.role === 'service_role') {
    return { id: 'service_role', role: 'service_role' };
  }

  const { data: { user }, error: authError } = await supabaseClient.auth.getUser(token);
  if (authError || !user) {
    throw new Error('Unauthorized: Invalid or expired token');
  }

  const { data: profile, error: profileError } = await supabaseClient
    .from('profiles')
    .select('role')
    .eq('id', user.id)
    .single();

  if (profileError || profile?.role !== 'admin') {
    throw new Error('Unauthorized: Admin role required');
  }

  return user;
}

export async function logToCronMetrics(
  supabaseClient: any,
  jobName: string,
  success: boolean,
  processedCount: number,
  startTime: number
) {
  const duration = Date.now() - startTime;
  await supabaseClient.from('cron_metrics').insert({
    job_name: jobName,
    success_count: success ? processedCount : 0,
    failure_count: success ? 0 : processedCount,
    avg_execution_time_ms: duration,
    status: success ? 'completed' : 'failed'
  });
}

export async function logAudit(
  supabaseClient: any,
  action: string,
  module: string,
  recordId: string,
  userId: string,
  details: any,
  logicVersion: string
) {
  await supabaseClient.from('audit_logs').insert({
    action_type: action,
    module_name: module,
    record_id: recordId,
    performed_by: userId,
    details,
    logic_version: logicVersion
  });
}
