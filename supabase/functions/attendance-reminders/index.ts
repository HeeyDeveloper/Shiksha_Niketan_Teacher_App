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
        const todayStr = now.toISOString().split('T')[0]
        const currentTimeStr = now.toTimeString().split(' ')[0] // HH:MM:SS

        // 1. Fetch all profiles with assigned shifts
        const { data: profiles, error: profileError } = await supabaseClient
            .from('profiles')
            .select('id, full_name, weekday_shift_id, shifts(name, start_time, end_time)')
            .not('weekday_shift_id', 'is', null)

        if (profileError) throw profileError

        const notificationPromises: Promise<any>[] = []
        const results: Array<{ user: string; action: string }> = []

        for (const profile of (profiles ?? []) as any[]) {
            const shift = profile.shifts as any
            if (!shift) continue

            const startTime = shift.start_time
            const endTime = shift.end_time

            const [sh, sm, ss] = startTime.split(':').map(Number)
            const [eh, em, es] = endTime.split(':').map(Number)

            const shiftStartDate = new Date(now)
            shiftStartDate.setHours(sh, sm, ss, 0)

            const shiftEndDate = new Date(now)
            shiftEndDate.setHours(eh, em, es, 0)

            const { data: attendance } = await supabaseClient
                .from('attendance')
                .select()
                .eq('user_id', profile.id)
                .eq('date', todayStr)
                .maybeSingle()

            const reminderWindowStart = new Date(shiftStartDate.getTime() - 15 * 60000)
            if (!attendance && now >= reminderWindowStart && now < shiftStartDate) {
                notificationPromises.push(triggerNotification(supabaseClient, profile.id,
                    `Reminder: Your shift starts at ${startTime}. Please mark your login attendance soon inside the campus.`,
                    'LOGIN_REMINDER'))
                results.push({ user: profile.full_name, action: 'LOGIN_REMINDER_QUEUED' })
            }

            const logoutReminderWindow = new Date(shiftEndDate.getTime() + 60 * 60000)
            if (attendance && !attendance.check_out && now >= shiftEndDate && now <= logoutReminderWindow) {
                notificationPromises.push(triggerNotification(supabaseClient, profile.id,
                    `Reminder: Your shift ended at ${endTime}. Please don't forget to mark your logout attendance.`,
                    'LOGOUT_REMINDER'))
                results.push({ user: profile.full_name, action: 'LOGOUT_REMINDER_QUEUED' })
            }

            if (!attendance && now > logoutReminderWindow) {
                // Auto-absent is a DB write, we can also parallelize this but carefully
                notificationPromises.push(
                    supabaseClient.from('attendance').insert({
                        user_id: profile.id,
                        date: todayStr,
                        status: 'absent',
                        remarks: 'Auto-marked absent: No attendance recorded after shift conclusion.'
                    }).then(() => triggerNotification(supabaseClient, profile.id,
                        `System Note: You have been marked ABSENT for today as no attendance was recorded within the required window.`,
                        'AUTO_ABSENT'))
                )
                results.push({ user: profile.full_name, action: 'AUTO_ABSENT_QUEUED' })
            }
        }

        // Execute all notifications and DB writes in parallel
        await Promise.all(notificationPromises)

        return new Response(JSON.stringify({ success: true, results }), {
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

async function triggerNotification(supabase: any, userId: string, message: string, _scenario: string) {
    // Insert an in-app notification so the staff member sees the reminder
    await supabase.from('notifications').insert({
        user_id: userId,
        title: 'Attendance Reminder',
        message,
        type: 'attendance_alert',
    })
}
