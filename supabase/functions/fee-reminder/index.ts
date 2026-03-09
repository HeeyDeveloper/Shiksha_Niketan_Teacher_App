// @ts-expect-error Deno module import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

// ─── IDE COMPATIBILITY ────────────────────────────────────────────────────────
declare const Deno: {
    serve: (handler: (req: Request) => Promise<Response>) => void;
    env: { get: (key: string) => string | undefined };
};

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

// ─── Robust Indian Phone Formatter ──────────────────────────────────────────
function formatPhone(raw: string): string {
    let digits = raw.replace(/\D/g, "");
    while (digits.startsWith("0")) digits = digits.substring(1);
    if (digits.length > 12 && digits.startsWith("9191")) digits = digits.substring(2);
    if (digits.length === 10) return "91" + digits;
    if (digits.length >= 10) {
        const last10 = digits.slice(-10);
        return "91" + last10;
    }
    return digits;
}

async function sendRawMessage(
    phoneNumberId: string,
    accessToken: string,
    to: string,
    text: string
): Promise<void> {
    const url = `https://graph.facebook.com/v19.0/${phoneNumberId}/messages`
    const res = await fetch(url, {
        method: "POST",
        headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
        },
        body: JSON.stringify({
            messaging_product: "whatsapp",
            to,
            type: "text",
            text: { body: text },
        }),
    })

    if (!res.ok) {
        const data = await res.json()
        throw new Error(JSON.stringify(data))
    }
}

async function sendWhatsAppDocument(
    phoneNumberId: string,
    accessToken: string,
    to: string,
    documentUrl: string,
    fileName: string
): Promise<void> {
    const url = `https://graph.facebook.com/v19.0/${phoneNumberId}/messages`
    const res = await fetch(url, {
        method: "POST",
        headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
        },
        body: JSON.stringify({
            messaging_product: "whatsapp",
            to,
            type: "document",
            document: {
                link: documentUrl,
                filename: fileName,
            },
        }),
    })

    if (!res.ok) {
        const data = await res.json()
        console.error(`[WA-DOC] Error for ${to}:`, data)
    }
}

async function sendBrandedTemplate(
    phoneNumberId: string,
    accessToken: string,
    to: string,
    templateName: string,
    parentName: string,
    bodyText: string,
    pdfUrl?: string,
    pdfFileName?: string
): Promise<void> {
    const url = `https://graph.facebook.com/v19.0/${phoneNumberId}/messages`

    const body = {
        messaging_product: "whatsapp",
        to,
        type: "template",
        template: {
            name: templateName,
            language: { code: "en" },
            components: [
                {
                    type: "body",
                    parameters: [
                        { type: "text", text: parentName },
                        { type: "text", text: bodyText }
                    ]
                }
            ]
        }
    }

    const res = await fetch(url, {
        method: "POST",
        headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
        },
        body: JSON.stringify(body),
    })

    if (!res.ok) {
        const data = await res.json()
        throw new Error(`Meta Error: ${JSON.stringify(data)}`)
    }

    if (pdfUrl) {
        await sendWhatsAppDocument(phoneNumberId, accessToken, to, pdfUrl, pdfFileName || "Document.pdf");
    }
}

Deno.serve(async (req: Request) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders })

    try {
        const supabaseUrl = Deno.env.get("SUPABASE_URL")!
        const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
        const phoneNumberId = Deno.env.get("WA_PHONE_NUMBER_ID")
        const accessToken = Deno.env.get("WA_ACCESS_TOKEN")
        const db = createClient(supabaseUrl, supabaseKey)

        let body: any = {}
        try { body = await req.json() } catch { body = { type: 'daily_check' } }
        const { type } = body // 'daily_check' | 'manual'

        // 1. Load Settings from system_settings
        const { data: settingsData } = await db.from('system_settings').select('value').eq('id', 'billing_config').maybeSingle()
        const config = settingsData?.value || {}

        if (config.auto_reminders === false && type !== 'manual') {
            console.log("[FEE-REMINDER] Automation is disabled in settings. Skipping.");
            return new Response(JSON.stringify({ success: true, message: "Disabled" }), { headers: corsHeaders })
        }

        // 2. Schedule Check (for daily cron)
        if (type === 'daily_check') {
            const today = new Date().getDate();
            const reminderDays = config.reminder_days || []
            if (!reminderDays.includes(today)) {
                console.log(`[FEE-REMINDER] Today (${today}) is not a scheduled reminder day (${reminderDays}). Skipping.`);
                return new Response(JSON.stringify({ success: true, message: "Not a reminder day" }), { headers: corsHeaders })
            }
        }

        // 3. Credentials Check
        if (!phoneNumberId || !accessToken) {
            throw new Error("WA credentials missing in environment variables")
        }

        // 4. Fetch Active Students with Balances and Transaction Data
        // We fetch invoices and payments because the template has placeholders for monthly debit/credit
        const { data: students, error: studentError } = await db
            .from('students')
            .select(`
                id, 
                full_name, 
                current_balance, 
                parents(parent_name, phone_number),
                fee_invoices(total_amount, created_at),
                fee_payments(amount_paid, created_at)
            `)
            .eq('is_active', true)
            .gt('current_balance', 0)

        if (studentError) throw studentError

        // Configuration for Branded Template
        const bodyTemplate = config.reminder_template || "Here is the latest fee statement for [Student Name]:\n• Previous Dues: ₹[Previous Dues]\n• Current Month Charges: ₹[Monthly Debit]\n• Amount Paid: ₹[Monthly Credit]\n\nTotal Outstanding Balance: ₹[Outstanding]"
        const templateName = config.whatsapp_template_name || "fee_statement_notification"

        let sent = 0
        let failed = 0
        const firstOfMonth = new Date();
        firstOfMonth.setDate(1);
        firstOfMonth.setHours(0, 0, 0, 0);

        for (const student of students ?? []) {
            try {
                const parent = (student as any).parents
                if (!parent?.phone_number) continue

                // Calculate Monthly Debit/Credit for placeholders
                const monthlyDebit = (student.fee_invoices ?? [])
                    .filter((inv: any) => new Date(inv.created_at) >= firstOfMonth)
                    .reduce((sum: number, inv: any) => sum + parseFloat(inv.total_amount), 0)

                const monthlyCredit = (student.fee_payments ?? [])
                    .filter((pay: any) => new Date(pay.created_at) >= firstOfMonth)
                    .reduce((sum: number, pay: any) => sum + parseFloat(pay.amount_paid), 0)

                const previousDues = parseFloat(student.current_balance) - (monthlyDebit - monthlyCredit)
                const parentName = parent.parent_name ?? 'Parent'

                // Populate Template Body
                let finalBody = bodyTemplate
                    .replace(/\[Parent Name\]/g, parentName)
                    .replace(/\[Student Name\]/g, student.full_name)
                    .replace(/\[Monthly Debit\]/g, monthlyDebit.toFixed(0))
                    .replace(/\[Monthly Credit\]/g, monthlyCredit.toFixed(0))
                    .replace(/\[Previous Dues\]/g, previousDues.toFixed(0))
                    .replace(/\[Outstanding\]/g, parseFloat(student.current_balance).toFixed(0))

                const formattedPhone = formatPhone(parent.phone_number)

                await sendBrandedTemplate(
                    phoneNumberId,
                    accessToken,
                    formattedPhone,
                    templateName,
                    parentName,
                    finalBody
                )
                sent++
            } catch (err: any) {
                console.error(`[FEE-REMINDER] Failed for ${student.full_name}:`, err.message)
                failed++
            }
        }

        return new Response(
            JSON.stringify({ success: true, sent, failed }),
            { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        )
    } catch (err: any) {
        console.error(`[FEE-REMINDER] Fatal Error: ${err.message}`)
        return new Response(JSON.stringify({ success: false, error: err.message }), {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 500
        })
    }
})
