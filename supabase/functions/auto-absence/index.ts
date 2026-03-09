import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

/**
 * AUTO-ABSENCE FUNCTION
 * ----------------------
 * Runs daily at 3pm IST via pg_cron.
 * For every teacher who had no check-in today, no approved leave, and it is a working day:
 *   → Inserts an 'absent' attendance record
 *   → Inserts a notification for the teacher
 */
Deno.serve(async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders })

    try {
        const supabaseUrl = Deno.env.get("SUPABASE_URL")!
        const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
        const db = createClient(supabaseUrl, supabaseKey)

        const today = new Date()
        const dateStr = today.toISOString().split('T')[0]
        const dayOfWeek = today.getDay() // 0=Sun 6=Sat

        // Skip weekends
        if (dayOfWeek === 0 || dayOfWeek === 6) {
            return new Response(JSON.stringify({ message: "Weekend – skipped" }), {
                headers: { ...corsHeaders, "Content-Type": "application/json" }
            })
        }

        // Check if today is a public/school holiday in campus_calendar
        const { data: holiday } = await db
            .from('campus_calendar')
            .select('id')
            .eq('date', dateStr)
            .eq('day_type', 'Holiday')
            .maybeSingle()

        if (holiday) {
            return new Response(JSON.stringify({ message: `Holiday on ${dateStr} – skipped` }), {
                headers: { ...corsHeaders, "Content-Type": "application/json" }
            })
        }

        // Get active academic year
        const { data: activeYear } = await db
            .from('academic_years')
            .select('id')
            .eq('is_active', true)
            .single()

        if (!activeYear) throw new Error("No active academic year")

        // Get all teachers
        const { data: teachers } = await db
            .from('profiles')
            .select('id, full_name')
            .eq('role', 'teacher')

        if (!teachers || teachers.length === 0) {
            return new Response(JSON.stringify({ message: "No teachers found" }), {
                headers: { ...corsHeaders, "Content-Type": "application/json" }
            })
        }

        let markedAbsent = 0

        for (const teacher of teachers) {
            // Skip if already has attendance for today
            const { data: existing } = await db
                .from('attendance')
                .select('id')
                .eq('teacher_id', teacher.id)
                .eq('date', dateStr)
                .maybeSingle()

            if (existing) continue

            // Skip if has approved leave for today
            const { data: leave } = await db
                .from('leave_requests')
                .select('id')
                .eq('teacher_id', teacher.id)
                .eq('status', 'approved')
                .lte('start_date', dateStr)
                .gte('end_date', dateStr)
                .maybeSingle()

            if (leave) continue

            // Mark absent
            await db.from('attendance').insert({
                teacher_id: teacher.id,
                academic_year_id: activeYear.id,
                date: dateStr,
                status: 'absent',
                check_in_time: null,
                check_out_time: null,
                is_auto_marked: true,
            })

            // Insert notification for teacher
            await db.from('notifications').insert({
                user_id: teacher.id,
                title: 'Absence Recorded',
                message: `Your attendance for ${dateStr} has been marked Absent. If this is an error, please contact admin.`,
                type: 'attendance_alert',
            })

            markedAbsent++
        }

        return new Response(
            JSON.stringify({ success: true, date: dateStr, markedAbsent }),
            { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        )
    } catch (err: any) {
        console.error(`[AUTO-ABSENCE] Error: ${err.message}`)
        return new Response(JSON.stringify({ success: false, error: err.message }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 500,
        })
    }
})
