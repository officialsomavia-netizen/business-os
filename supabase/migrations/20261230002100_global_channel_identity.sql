-- Provider account identifiers are global to a channel; one phone number cannot belong to two tenants.
create unique index channel_connections_global_external_identity
on public.channel_connections(channel,external_account_id)
where external_account_id is not null;
