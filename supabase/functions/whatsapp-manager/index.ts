import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
    // 1. Handle CORS preflight
    if (req.method === 'OPTIONS') {
        return new Response('ok', { headers: corsHeaders })
    }

    try {
        // 2. Setup Supabase Client
        const supabaseUrl = Deno.env.get('SUPABASE_URL')
        const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

        if (!supabaseUrl || !supabaseKey) {
            throw new Error('Server configuration error: SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY is missing.')
        }

        const supabaseClient = createClient(supabaseUrl, supabaseKey)

        // 3. Parse request body safely
        let body: any
        try {
            const text = await req.text()
            body = JSON.parse(text)
        } catch (e) {
            throw new Error('Invalid JSON in request body.')
        }

        const { userId, message } = body

        if (!userId || !message) {
            throw new Error('Missing required fields: userId and message are required.')
        }

        console.log(`[WhatsApp] Resolving recipient for userId: ${userId}`)

        // 4. Resolve Recipient
        let phone = ''
        let recipientName = ''

        // Check profiles table first
        const { data: profile, error: profileError } = await supabaseClient
            .from('profiles')
            .select('full_name, phone')
            .eq('id', userId)
            .maybeSingle()

        if (profileError) {
            console.error(`[WhatsApp] Profiles table error: ${profileError.message}`)
        }

        if (profile?.phone) {
            phone = profile.phone
            recipientName = profile.full_name || 'User'
            console.log(`[WhatsApp] Found in profiles: ${recipientName}`)
        } else {
            // Check students table if not found in profiles
            console.log(`[WhatsApp] User not in profiles, checking students...`)
            const { data: student, error: studentError } = await supabaseClient
                .from('students')
                .select('full_name, contact_no')
                .eq('id', userId)
                .maybeSingle()

            if (studentError) {
                console.error(`[WhatsApp] Students table error: ${studentError.message}`)
            }

            if (student?.contact_no) {
                phone = student.contact_no
                recipientName = student.full_name || 'Parent/Student'
                console.log(`[WhatsApp] Found in students: ${recipientName}`)
            }
        }

        if (!phone) {
            throw new Error('No valid phone number found for this userId in profiles or students.')
        }

        // 5. Format Phone Number (India logic)
        let cleanPhone = phone.replace(/[^0-9]/g, '')
        if (!cleanPhone.startsWith('91')) {
            cleanPhone = '91' + cleanPhone
        }
        console.log(`[WhatsApp] Formatted phone: ${cleanPhone}`)

        // 6. Check WhatsApp Credentials
        const WA_PHONE_NUMBER_ID = Deno.env.get('WA_PHONE_NUMBER_ID')
        const WA_ACCESS_TOKEN = Deno.env.get('WA_ACCESS_TOKEN')

        if (!WA_PHONE_NUMBER_ID || !WA_ACCESS_TOKEN) {
            console.warn(`[DRY RUN] WhatsApp credentials missing. Reaching ${cleanPhone} with message.`)
            return new Response(
                JSON.stringify({
                    success: true,
                    message: 'Dry run successful (credentials missing)',
                    phone: cleanPhone
                }),
                { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 200 }
            )
        }

        // 7. Send via Meta API
        console.log(`[WhatsApp] Sending Meta API request...`)
        const payload = {
            messaging_product: "whatsapp",
            to: cleanPhone,
            type: "template",
            template: {
                name: "rule_6_alert",
                language: { code: "en_US" },
                components: [
                    {
                        type: "body",
                        parameters: [
                            { type: "text", text: recipientName },
                            { type: "text", text: message }
                        ]
                    }
                ]
            }
        }

        const response = await fetch(
            `https://graph.facebook.com/v22.0/${WA_PHONE_NUMBER_ID}/messages`,
            {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${WA_ACCESS_TOKEN}`,
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify(payload)
            }
        )

        const result = await response.json()
        console.log(`[WhatsApp] Response Status: ${response.status}`)

        return new Response(
            JSON.stringify({
                success: response.ok,
                wa_response: result,
                phone: cleanPhone
            }),
            { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: response.ok ? 200 : 400 }
        )

    } catch (err: any) {
        const errMsg = err?.message || String(err)
        console.error(`[WhatsApp] Fatal Error: ${errMsg}`)
        return new Response(
            JSON.stringify({ success: false, error: errMsg }),
            { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 400 }
        )
    }
})
