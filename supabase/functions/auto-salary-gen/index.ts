import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

/**
 * AUTO-SALARY-GEN FUNCTION
 * -------------------------
 * Runs on the 5th of every month via pg_cron.
 * Generates a DRAFT salary record for each active teacher for the PREVIOUS month.
 * Does NOT finalize – admin must review and approve.
 *
 * Calculation:
 *   base_salary (from profiles/salaries config)
 *   - leave deductions (unpaid leave days * daily_rate)
 *   - late deductions
 *   - advance deductions (approved advances not yet deducted)
 *   + bonus (0 by default, admin can edit)
 *   = net_salary
 */
Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders })

    try {
        const supabaseUrl = Deno.env.get("SUPABASE_URL")!
        const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
        const db = createClient(supabaseUrl, supabaseKey)

        // Calculate previous month
        const now = new Date()
        const prevMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1)
        const monthLabel = prevMonth.toLocaleString('en-IN', { month: 'long', year: 'numeric' })
        const monthStart = prevMonth.toISOString().split('T')[0]
        const monthEnd = new Date(now.getFullYear(), now.getMonth(), 0).toISOString().split('T')[0]

        // Get active academic year
        const { data: activeYear } = await db
            .from('academic_years').select('id').eq('is_active', true).single()
        if (!activeYear) throw new Error("No active academic year")

        // Get all teachers
        const { data: teachers } = await db
            .from('profiles')
            .select('id, full_name, basic_salary')
            .eq('role', 'teacher')

        let generated = 0

        for (const teacher of teachers ?? []) {
            // Skip if draft already exists for this teacher + month
            const { data: existing } = await db
                .from('salaries')
                .select('id')
                .eq('teacher_id', teacher.id)
                .eq('month', monthStart)
                .maybeSingle()

            if (existing) continue

            const baseSalary = (teacher.basic_salary as number) ?? 0
            const daysInMonth = new Date(now.getFullYear(), now.getMonth(), 0).getDate()
            const dailyRate = daysInMonth > 0 ? baseSalary / daysInMonth : 0

            // Count attendance days in previous month
            const { data: attendanceRows } = await db
                .from('attendance')
                .select('status')
                .eq('teacher_id', teacher.id)
                .eq('academic_year_id', activeYear.id)
                .gte('date', monthStart)
                .lte('date', monthEnd)

            const presentDays = (attendanceRows ?? []).filter((r: any) =>
                r.status === 'present' || r.status === 'late'
            ).length
            const lateDays = (attendanceRows ?? []).filter((r: any) => r.status === 'late').length
            const absentDays = (attendanceRows ?? []).filter((r: any) => r.status === 'absent').length

            // Count approved unpaid leaves
            const { data: leaves } = await db
                .from('leave_applications')
                .select('leave_type, start_date, end_date')
                .eq('teacher_id', teacher.id)
                .eq('status', 'approved')
                .gte('start_date', monthStart)
                .lte('end_date', monthEnd)

            let unpaidLeaveDays = 0
            for (const leave of leaves ?? []) {
                if (leave.leave_type === 'unpaid') {
                    const start = new Date(leave.start_date)
                    const end = new Date(leave.end_date)
                    unpaidLeaveDays += Math.ceil((end.getTime() - start.getTime()) / 86400000) + 1
                }
            }

            // Approved advance to deduct this month
            const { data: advance } = await db
                .from('salary_advances')
                .select('id, amount')
                .eq('teacher_id', teacher.id)
                .eq('status', 'approved')
                .is('deducted_at', null)
                .maybeSingle()

            const advanceDeduction = advance ? (advance.amount as number) : 0

            // Late deduction: ₹50 per late day (configurable)
            const lateDeduction = lateDays * 50
            const unpaidLeaveDeduction = unpaidLeaveDays * dailyRate
            const absentDeduction = absentDays * dailyRate

            const netSalary = Math.max(
                0,
                baseSalary - lateDeduction - unpaidLeaveDeduction - absentDeduction - advanceDeduction
            )

            // Insert draft salary record
            await db.from('salaries').insert({
                teacher_id: teacher.id,
                academic_year_id: activeYear.id,
                month: monthStart,
                month_label: monthLabel,
                base_salary: baseSalary,
                present_days: presentDays,
                absent_days: absentDays,
                late_days: lateDays,
                late_deduction: lateDeduction,
                unpaid_leave_days: unpaidLeaveDays,
                leave_deduction: unpaidLeaveDeduction,
                advance_deduction: advanceDeduction,
                bonus: 0,
                net_salary: netSalary,
                status: 'draft',
                is_locked: false,
                salary_type: 'monthly',
                effective_date: monthStart,
            })

            // If advance was pulled, mark it as deducted
            if (advance) {
                await db.from('salary_advances')
                    .update({ deducted_at: new Date().toISOString(), status: 'deducted' })
                    .eq('id', advance.id)
            }

            // Notify admin about new draft
            const { data: admin } = await db
                .from('profiles').select('id').eq('role', 'admin').limit(1).single()
            if (admin) {
                await db.from('notifications').insert({
                    user_id: admin.id,
                    title: 'Salary Draft Ready',
                    message: `Draft salary for ${teacher.full_name} (${monthLabel}) has been auto-generated. Please review and approve.`,
                    type: 'salary_alert',
                })
            }

            generated++
        }

        return new Response(
            JSON.stringify({ success: true, month: monthLabel, generated }),
            { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        )
    } catch (err: any) {
        console.error(`[AUTO-SALARY-GEN] Error: ${err.message}`)
        return new Response(JSON.stringify({ success: false, error: err.message }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 500,
        })
    }
})
