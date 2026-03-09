import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req: Request) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders })

    try {
        const supabaseUrl = Deno.env.get("SUPABASE_URL")!
        const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
        const db = createClient(supabaseUrl, supabaseKey)

        // 0. Check if automation is enabled and if it's the right day
        const { data: settings } = await db.from('system_settings').select('value').eq('id', 'billing_config').maybeSingle();
        const config = settings?.value || {};

        if (config.auto_monthly_charges === false) {
            console.log("[GENERATE-FEES] Automation is disabled in settings. Skipping.");
            return new Response(JSON.stringify({ success: true, message: "Disabled in settings" }), {
                headers: { ...corsHeaders, "Content-Type": "application/json" }
            });
        }

        const generationDay = config.generation_day || 1;
        const generationTime = config.generation_time || "00:00";
        const [targetHour, targetMinute] = generationTime.split(':').map(Number);

        const now = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const istNow = new Date(now.getTime() + istOffset);
        const currentDay = istNow.getUTCDate();
        const currentHour = istNow.getUTCHours();
        const currentMinute = istNow.getUTCMinutes();

        const body = await req.json().catch(() => ({}));
        const { forceMonth, forceRun } = body;

        if (!forceRun && !forceMonth) {
            if (currentDay !== generationDay) {
                console.log(`[GENERATE-FEES] Today (${currentDay}) is not the configured generation day (${generationDay}). Skipping.`);
                return new Response(JSON.stringify({ success: true, message: "Not generation day" }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json" }
                });
            }

            if (currentHour < targetHour || (currentHour === targetHour && currentMinute < targetMinute)) {
                console.log(`[GENERATE-FEES] It is ${currentHour}:${currentMinute} IST, but target time is ${targetHour}:${targetMinute} IST. Not yet time. Skipping.`);
                return new Response(JSON.stringify({ success: true, message: "Not yet generation time today" }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json" }
                });
            }
        }

        // 1. Get Active Academic Year
        const { data: activeYear, error: yearError } = await db
            .from('academic_years')
            .select('id')
            .eq('is_active', true)
            .single()

        if (yearError || !activeYear) throw new Error("No active academic year found")

        // 2. Fetch all ACTIVE students in the active year
        const { data: students, error: studentError } = await db
            .from('student_academic_records')
            .select(`
                student_id, 
                class_name, 
                students!inner(
                    is_active, 
                    is_transport_applicable, 
                    transport_location_id, 
                    transport_fee_override
                )
            `)
            .eq('academic_year_id', activeYear.id)
            .eq('students.is_active', true)

        if (studentError) throw studentError

        // 3. Fetch all class fee configurations
        const { data: charges, error: chargeError } = await db
            .from('class_fee_config')
            .select('*')
            .eq('academic_year_id', activeYear.id)

        if (chargeError) throw chargeError

        // 3.5 Fetch transport locations
        const { data: transportLocs } = await db
            .from('transport_locations')
            .select('id, monthly_fee')
            .neq('status', 'inactive');

        // 4. Define current month (1st day) in IST (UTC+5:30)
        let monthStr: string;
        if (forceMonth) {
            monthStr = forceMonth;
        } else {
            const now = new Date();
            const istOffset = 5.5 * 60 * 60 * 1000;
            const istNow = new Date(now.getTime() + istOffset);
            monthStr = `${istNow.getUTCFullYear()}-${String(istNow.getUTCMonth() + 1).padStart(2, '0')}-01`;
        }

        let generatedCount = 0
        let updatedCount = 0

        for (const s of (students ?? [])) {
            let totalDelta = 0;
            const sInfo = s.students as any;

            // 1. Get current balance and existing tuition invoice
            const { data: student } = await db
                .from('students')
                .select('current_balance')
                .eq('id', s.student_id)
                .single()

            // --- TUITION FEE ---
            const classCharges = (charges ?? []).filter((c: any) => (c.class_name === s.class_name || c.class_name === 'Global'))
            const totalMonthlyTuition = classCharges.reduce((sum: number, c: any) => sum + (Number(c.monthly_tuition) || 0), 0)

            const { data: existingTuition } = await db
                .from('fee_invoices')
                .select('id, total_amount, due_amount')
                .eq('student_id', s.student_id)
                .eq('month_year', monthStr)
                .eq('fee_type', 'tuition')
                .maybeSingle()

            const oldTuitionTotal = Number(existingTuition?.total_amount) || 0
            const tuitionDelta = totalMonthlyTuition - oldTuitionTotal
            totalDelta += tuitionDelta

            if (existingTuition) {
                if (tuitionDelta !== 0) {
                    updatedCount++
                    await db.from('fee_invoices')
                        .update({
                            total_amount: totalMonthlyTuition,
                            due_amount: (Number(existingTuition.due_amount) || 0) + tuitionDelta,
                            remarks: 'Monthly Tuition Fee (Updated)'
                        })
                        .eq('id', existingTuition.id)
                }
            } else if (totalMonthlyTuition > 0) {
                generatedCount++
                await db.from('fee_invoices').insert({
                    student_id: s.student_id,
                    academic_year_id: activeYear.id,
                    month_year: monthStr,
                    total_amount: totalMonthlyTuition,
                    due_amount: totalMonthlyTuition,
                    status: 'unpaid',
                    fee_type: 'tuition',
                    remarks: 'Monthly Tuition Fee'
                })
            }

            // --- TRANSPORT FEE ---
            if (sInfo.is_transport_applicable) {
                let transportAmount = Number(sInfo.transport_fee_override) || 0;
                if (transportAmount === 0 && sInfo.transport_location_id) {
                    const loc = (transportLocs ?? []).find((l: any) => l.id == sInfo.transport_location_id);
                    transportAmount = Number(loc?.monthly_fee) || 0;
                }

                if (transportAmount > 0) {
                    const { data: existingTransport } = await db
                        .from('fee_invoices')
                        .select('id, total_amount, due_amount')
                        .eq('student_id', s.student_id)
                        .eq('month_year', monthStr)
                        .eq('fee_type', 'transport')
                        .maybeSingle()

                    const oldTransportTotal = Number(existingTransport?.total_amount) || 0
                    const transportDelta = transportAmount - oldTransportTotal
                    totalDelta += transportDelta

                    if (existingTransport) {
                        if (transportDelta !== 0) {
                            updatedCount++
                            await db.from('fee_invoices')
                                .update({
                                    total_amount: transportAmount,
                                    due_amount: (Number(existingTransport.due_amount) || 0) + transportDelta,
                                    remarks: 'Monthly Transport Fee (Updated)'
                                })
                                .eq('id', existingTransport.id)
                        }
                    } else {
                        generatedCount++
                        await db.from('fee_invoices').insert({
                            student_id: s.student_id,
                            academic_year_id: activeYear.id,
                            month_year: monthStr,
                            total_amount: transportAmount,
                            due_amount: transportAmount,
                            status: 'unpaid',
                            fee_type: 'transport',
                            remarks: 'Monthly Transport Fee'
                        })
                    }
                }
            }

            // 2. LEGACY BALANCE LOCK (One-time adjustment)
            const { data: unpaidInvoices } = await db
                .from('fee_invoices')
                .select('due_amount')
                .eq('student_id', s.student_id)
                .eq('status', 'unpaid')

            const invoicesTotal = (unpaidInvoices ?? []).reduce((sum: number, inv: any) => sum + (Number(inv.due_amount) || 0), 0)
            const legacyGap = (Number(student?.current_balance) || 0) - invoicesTotal

            if (legacyGap > 0.01) { // Gap exists
                await db.from('fee_invoices').insert({
                    student_id: s.student_id,
                    academic_year_id: activeYear.id,
                    month_year: '2026-01-01', // Past date for legacy
                    total_amount: legacyGap,
                    due_amount: legacyGap,
                    status: 'unpaid',
                    fee_type: 'legacy_balance',
                    remarks: 'LEGACY DUES (Adjustment)'
                })
            }

            // 3. Update the master student balance if needed
            // Note: DB triggers handle this automatically on invoice change, 
            // but we do it explicitly to handle cases where balance might be out of sync.
            if (totalDelta !== 0) {
                const newBalance = (Number(student?.current_balance) || 0) + totalDelta
                await db.from('students')
                    .update({ current_balance: newBalance })
                    .eq('id', s.student_id)
            }
        }

        return new Response(JSON.stringify({
            success: true,
            month: monthStr,
            generated: generatedCount,
            synced: updatedCount
        }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" }
        })

    } catch (err: any) {
        return new Response(JSON.stringify({ success: false, error: err.message }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 500,
        })
    }
})
