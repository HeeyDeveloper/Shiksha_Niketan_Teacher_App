// @ts-expect-error Deno module import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
declare const Deno: any;

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req: any) => {
    if (req.method === 'OPTIONS') {
        return new Response('ok', { headers: corsHeaders })
    }

    try {
        const supabaseClient = createClient(
            Deno.env.get('SUPABASE_URL') ?? '',
            Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
        )

        const now = new Date()
        const dayOfMonth = now.getDate()

        // 1. Fetch Late Fee Configuration
        const { data: setting } = await supabaseClient
            .from('system_settings')
            .select()
            .eq('id', 'late_fee_config')
            .maybeSingle()

        const config = setting ? setting.value : { amount: 50, day_of_month: 10 }

        // 2. Only run if it's the target day (usually the 11th)
        if (dayOfMonth < config.day_of_month) {
            return new Response(JSON.stringify({ message: 'Not yet late fee day' }), { status: 200 })
        }

        // 3. Find unpaid invoices for the current month that don't have a late fee yet
        const monthYearStr = new Date(now.getFullYear(), now.getMonth(), 1).toISOString().split('T')[0]

        const { data: invoices, error: invError } = await supabaseClient
            .from('fee_invoices')
            .select('id, student_id, due_amount, late_fee_amount')
            .eq('status', 'unpaid')
            .eq('month_year', monthYearStr)
            .eq('late_fee_amount', 0)

        if (invError) throw invError

        const invoiceUpdates = []
        const studentCredits: Record<string, number> = {}

        for (const inv of invoices) {
            const newDue = inv.due_amount + config.amount

            invoiceUpdates.push({
                id: inv.id,
                student_id: inv.student_id,
                month_year: monthYearStr,
                late_fee_amount: config.amount,
                due_amount: newDue
            })

            studentCredits[inv.student_id] = (studentCredits[inv.student_id] || 0) + config.amount
        }

        // 4. Batch Update Invoices
        if (invoiceUpdates.length > 0) {
            await supabaseClient.from('fee_invoices').upsert(invoiceUpdates)
        }

        // 5. Batch Update Student Balances (using RPC or Promise.all if count is small)
        // Since students might need complex balance updates, we'll fetch then update in parallel for now,
        // but better would be a dedicated RPC for balance adjustment.
        const studentIds = Object.keys(studentCredits)
        if (studentIds.length > 0) {
            const { data: students } = await supabaseClient.from('students').select('id, current_balance').in('id', studentIds)

            if (students) {
                const studentUpserts = students.map((s: any) => ({
                    id: s.id,
                    current_balance: s.current_balance + studentCredits[s.id]
                }))
                await supabaseClient.from('students').upsert(studentUpserts)
            }
        }

        return new Response(JSON.stringify({ success: true, processedCount: invoiceUpdates.length }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 200,
        })
    } catch (error: any) {
        return new Response(JSON.stringify({ error: error.message }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 400,
        })
    }
})
