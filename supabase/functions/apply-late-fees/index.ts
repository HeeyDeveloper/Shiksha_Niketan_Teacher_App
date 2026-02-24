import { serve } from "std/http/server"
import { createClient } from "supabase"

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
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

        const results = []

        for (const inv of invoices) {
            const newDue = inv.due_amount + config.amount

            // Update Invoice
            await supabaseClient.from('fee_invoices').update({
                late_fee_amount: config.amount,
                due_amount: newDue
            }).eq('id', inv.id)

            // Update Student Balance
            const { data: student } = await supabaseClient.from('students').select('current_balance').eq('id', inv.student_id).single()
            if (student) {
                await supabaseClient.from('students').update({
                    current_balance: student.current_balance + config.amount
                }).eq('id', inv.student_id)
            }

            results.push({ invoiceId: inv.id, studentId: inv.student_id, penalty: config.amount })
        }

        return new Response(JSON.stringify({ success: true, processedCount: results.length }), {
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
