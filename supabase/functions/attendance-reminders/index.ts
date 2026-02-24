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
        const todayStr = now.toISOString().split('T')[0]
        const currentTimeStr = now.toTimeString().split(' ')[0] // HH:MM:SS

        // 1. Fetch all profiles with assigned shifts
        const { data: profiles, error: profileError } = await supabaseClient
            .from('profiles')
            .select('id, full_name, assigned_shift_id, shifts(name, start_time, end_time)')
            .not('assigned_shift_id', 'is', null)

        if (profileError) throw profileError

        const results = []

        for (const profile of profiles) {
            const shift = profile.shifts as any
            if (!shift) continue

            const startTime = shift.start_time
            const endTime = shift.end_time

            // Calculate time differences for reminders
            const [sh, sm, ss] = startTime.split(':').map(Number)
            const [eh, em, es] = endTime.split(':').map(Number)

            const shiftStartDate = new Date(now)
            shiftStartDate.setHours(sh, sm, ss, 0)

            const shiftEndDate = new Date(now)
            shiftEndDate.setHours(eh, em, es, 0)

            // Fetch attendance for today
            const { data: attendance } = await supabaseClient
                .from('attendance')
                .select()
                .eq('user_id', profile.id)
                .eq('date', todayStr)
                .maybeSingle()

            // A. LOGIN REMINDER (15 mins before shift start)
            const reminderWindowStart = new Date(shiftStartDate.getTime() - 15 * 60000)
            if (!attendance && now >= reminderWindowStart && now < shiftStartDate) {
                // Send WhatsApp Reminder
                await triggerNotification(supabaseClient, profile.id,
                    `Reminder: Your shift starts at ${startTime}. Please mark your login attendance soon inside the campus.`,
                    'LOGIN_REMINDER')
                results.push({ user: profile.full_name, action: 'LOGIN_REMINDER_SENT' })
            }

            // B. LOGOUT REMINDER (1 hour after shift end)
            const logoutReminderWindow = new Date(shiftEndDate.getTime() + 60 * 60000)
            if (attendance && !attendance.check_out && now >= shiftEndDate && now <= logoutReminderWindow) {
                await triggerNotification(supabaseClient, profile.id,
                    `Reminder: Your shift ended at ${endTime}. Please don't forget to mark your logout attendance.`,
                    'LOGOUT_REMINDER')
                results.push({ user: profile.full_name, action: 'LOGOUT_REMINDER_SENT' })
            }

            // C. AUTO-ABSENT (After logout reminder window if still no attendance)
            if (!attendance && now > logoutReminderWindow) {
                await supabaseClient.from('attendance').insert({
                    user_id: profile.id,
                    date: todayStr,
                    status: 'absent',
                    remarks: 'Auto-marked absent: No attendance recorded after shift conclusion.'
                })

                await triggerNotification(supabaseClient, profile.id,
                    `System Note: You have been marked ABSENT for today as no attendance was recorded within the required window.`,
                    'AUTO_ABSENT')

                results.push({ user: profile.full_name, action: 'AUTO_ABSENT_MARKED' })
            }
        }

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

async function triggerNotification(supabase: any, userId: string, message: string, scenario: string) {
    // This triggers the existing whatsapp-manager function
    await supabase.functions.invoke('whatsapp-manager', {
        body: { userId, message, scenario }
    })
}
