// @ts-expect-error Deno module import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
declare const Deno: any;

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

        const executionTime = new Date();
        const istOffset = 5.5 * 60 * 60 * 1000;
        const executionIstNow = new Date(executionTime.getTime() + istOffset);
        const currentDay = executionIstNow.getUTCDate();
        const currentHour = executionIstNow.getUTCHours();
        const currentMinute = executionIstNow.getUTCMinutes();

        const body = await req.json().catch(() => ({}));
        const { forceMonth, forceRun } = body;

        // ── Determine current month string (IST) ────────────────────────────────
        const currentIstForMonth = new Date(new Date().getTime() + istOffset);
        const currentMonthStr = `${currentIstForMonth.getUTCFullYear()}-${String(currentIstForMonth.getUTCMonth() + 1).padStart(2, '0')}-01`;

        if (!forceRun && !forceMonth) {
            // ── Guard 1: not yet the generation day ──────────────────────────────
            if (currentDay < generationDay) {
                console.log(`[GENERATE-FEES] Today (${currentDay}) is before generation day (${generationDay}). Skipping.`);
                return new Response(JSON.stringify({ success: true, message: "Too early in the month" }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json" }
                });
            }

            // ── Guard 2: not yet the target time on generation day ───────────────
            if (currentDay === generationDay &&
                (currentHour < targetHour || (currentHour === targetHour && currentMinute < targetMinute))) {
                console.log(`[GENERATE-FEES] Not yet generation time today. Skipping.`);
                return new Response(JSON.stringify({ success: true, message: "Not yet generation time today" }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json" }
                });
            }

            // ── Guard 3: already ran this month (idempotency) ────────────────────
            // This prevents the hourly cron from re-running all fee logic after the
            // generation day has passed. Only forceRun / forceMonth bypass this.
            const { data: lastRunSetting } = await db.from('system_settings')
                .select('value').eq('id', 'last_fee_generation').maybeSingle();
            const lastGeneratedMonth = lastRunSetting?.value?.month ?? null;
            if (lastGeneratedMonth === currentMonthStr) {
                console.log(`[GENERATE-FEES] Already ran for ${currentMonthStr}. Skipping.`);
                return new Response(JSON.stringify({ success: true, message: `Already generated for ${currentMonthStr}` }), {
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
                    full_name,
                    current_balance,
                    is_transport_applicable, 
                    transport_location_id, 
                    transport_fee_override
                )
            `)
            .eq('academic_year_id', activeYear.id)
            .eq('status', 'active')

        if (studentError) throw studentError
        const studentIds = (students ?? []).map((s: any) => s.student_id);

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
        let monthLabel: string;
        if (forceMonth) {
            monthStr = forceMonth;
            const forcedDate = new Date(forceMonth);
            monthLabel = forcedDate.toLocaleString('default', { month: 'long', timeZone: 'UTC' });
        } else {
            const currentIstNow = new Date(new Date().getTime() + (5.5 * 60 * 60 * 1000));
            monthStr = `${currentIstNow.getUTCFullYear()}-${String(currentIstNow.getUTCMonth() + 1).padStart(2, '0')}-01`;
            monthLabel = currentIstNow.toLocaleString('default', { month: 'long', timeZone: 'UTC' });
        }

        // 5. Pre-fetch existing invoices for this month to avoid N+1 queries
        const { data: allMarchInvoices } = await db
            .from('fee_invoices')
            .select('id, student_id, total_amount, due_amount, fee_type')
            .eq('month_year', monthStr)
            .in('student_id', studentIds)
            .in('fee_type', ['tuition', 'transport']);

        let generatedCount = 0
        let updatedCount = 0

        for (const s of (students ?? []) as any[]) {
            let totalDelta = 0;
            const sInfo = s.students as any;
            const studentCurrentBalance = Number(sInfo.current_balance) || 0;

            // --- TUITION FEE ---
            const classCharges = (charges ?? []).filter((c: any) => (c.class_name === s.class_name || c.class_name === 'Global'))
            const totalMonthlyTuition = classCharges.reduce((sum: number, c: any) => sum + (Number(c.monthly_tuition) || 0), 0)

            const existingTuition = (allMarchInvoices ?? []).find((inv: any) => inv.student_id === s.student_id && inv.fee_type === 'tuition');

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
                                remarks: `Monthly Tuition Fee - ${monthLabel} (Updated)`
                            })
                            .eq('id', existingTuition.id)
                    }
                } else if (totalMonthlyTuition > 0) {
                    generatedCount++
                    // upsert instead of insert — belt-and-suspenders against duplicate rows
                    await db.from('fee_invoices').upsert({
                        student_id: s.student_id,
                        academic_year_id: activeYear.id,
                        month_year: monthStr,
                        total_amount: totalMonthlyTuition,
                        due_amount: totalMonthlyTuition,
                        status: 'unpaid',
                        fee_type: 'tuition',
                        remarks: `Monthly Tuition Fee - ${monthLabel}`
                    }, { onConflict: 'student_id,month_year,fee_type,academic_year_id', ignoreDuplicates: true })
                }

            // --- TRANSPORT FEE ---
            if (sInfo.is_transport_applicable) {
                let transportAmount = Number(sInfo.transport_fee_override) || 0;
                if (transportAmount === 0 && sInfo.transport_location_id) {
                    const loc = (transportLocs ?? []).find((l: any) => l.id == sInfo.transport_location_id);
                    transportAmount = Number(loc?.monthly_fee) || 0;
                }

                if (transportAmount > 0) {
                    const existingTransport = (allMarchInvoices ?? []).find((inv: any) => inv.student_id === s.student_id && inv.fee_type === 'transport');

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
                                    remarks: `Monthly Transport Fee - ${monthLabel} (Updated)`
                                })
                                .eq('id', existingTransport.id)
                        }
                    } else {
                        generatedCount++
                        await db.from('fee_invoices').upsert({
                            student_id: s.student_id,
                            academic_year_id: activeYear.id,
                            month_year: monthStr,
                            total_amount: transportAmount,
                            due_amount: transportAmount,
                            status: 'unpaid',
                            fee_type: 'transport',
                            remarks: `Monthly Transport Fee - ${monthLabel}`
                        }, { onConflict: 'student_id,month_year,fee_type,academic_year_id', ignoreDuplicates: true })
                    }
                }
            }

            // 2. LEGACY BALANCE LOCK (Disabled)
            // This logic is removed as it creates infinite loops when combined with real-time DB triggers.
            // Balance synchronization is now handled exclusively by public.fn_sync_student_balance() in the database.

            // 3. Update the master student balance if needed
            // NOTE: We no longer manually update student.current_balance here.
            // A database trigger (trg_sync_balance_invoices) handles this automatically
            // whenever a fee_invoice is inserted or updated.

            if (totalDelta !== 0) {
                // 4. SEND WHATSAPP ALERT (Instant Notification)
                // We only send if something was actually changed/added
                try {
                    // Fetch fresh balance to reflect the changes made above (after trigger execution)
                    const { data: freshStudent } = await db.from('students').select('current_balance').eq('id', s.student_id).single();
                    const currentBalance = freshStudent?.current_balance || 0;

                    const studentName = sInfo.full_name || "Student";
                    const totalCharge = totalMonthlyTuition + (sInfo.is_transport_applicable ? (Number(sInfo.transport_fee_override) || transportLocs?.find((l: any) => l.id == sInfo.transport_location_id)?.monthly_fee || 0) : 0);

                    console.log(`[GENERATE-FEES] Triggering WhatsApp Alert for ${studentName}...`);
                    // No PDF is generated at fee-generation time, so use fee_statement_notification
                    // (text-only template, no DOCUMENT header) to avoid Meta error #132012.
                    const bodyText = `New monthly fees of ₹${totalCharge} have been charged for ${monthLabel}. Total outstanding: ₹${currentBalance}.`;
                    await fetch(`${supabaseUrl}/functions/v1/whatsapp-manager`, {
                        method: "POST",
                        headers: {
                            "Authorization": `Bearer ${supabaseKey}`,
                            "apikey": supabaseKey,
                            "Content-Type": "application/json",
                        },
                        body: JSON.stringify({
                            action: "fee_statement_notification",
                            student_id: s.student_id,
                            due_amount: totalCharge,
                            month_label: monthLabel,
                            month: monthLabel,
                            total_billed: totalCharge,
                            total_paid: 0,
                            net_balance: currentBalance,
                            body_text: bodyText,
                        })
                    }).catch(e => console.error(`[GENERATE-FEES] WhatsApp Alert failed for ${studentName}:`, e.message));
                } catch (waErr) {
                    console.error("[GENERATE-FEES] WA Alert logic error:", waErr);
                }
            }
        }

        // ── Mark this month as done so the hourly cron skips until next month ──
        if (!forceRun && !forceMonth) {
            await db.from('system_settings').upsert({
                id: 'last_fee_generation',
                value: { month: currentMonthStr, ran_at: new Date().toISOString() }
            }, { onConflict: 'id' });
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
