#ifndef TICKSCALPER_HEADERS_MQH
#define TICKSCALPER_HEADERS_MQH

// Single source of truth for the integrated observer output schemas (STR1_E3_SCHEMA_0.1).
// Collector/event fields retain v0.4.2 ancestry; feature rows extend it with E3 candidate/intent telemetry.
// Every data row starts with the 11 identity fields below.
#define STR1_ID_FIELDS "build_id,schema_version,run_id,tester_id,broker_profile,company,server,account_mode,symbol,profile_id,config_id"

string Str1HdrEvents(void)
  {
   return(STR1_ID_FIELDS+",event_seq,event_type,reason,mono_us,time_current_last_known_server,time_trade_server_calc,time_local_pc,time_gmt_pc_derived,gmt_offset_s_pc_derived,run_state,run_status,warmup_records,raw_accepted,raw_written,callbacks_accepted,callbacks_written,feature_rows_accepted,feature_rows_written,poll_rows_accepted,poll_rows_written,overflow_total,write_failures_total,raw_queue_high_water");
  }

string Str1HdrRaw(void)
  {
   return(STR1_ID_FIELDS+",quote_sequence,poll_id,batch_pos,ms_ordinal,tick_time,tick_time_msc,flags,bid,ask,last,volume,volume_real,spread_price,spread_points,spread_ticks,raw_validation,feature_eligible,feature_rejection_reason,bid_flag_value_status,ask_flag_value_status,unknown_flags_mask,poll_start_us,poll_end_us,batch_observed_us,poll_sync_status");
  }

string Str1HdrCallbacks(void)
  {
   return(STR1_ID_FIELDS+",callback_seq,entry_us,time_local_pc,snapshot_ok,snap_time_msc,snap_flags,snap_bid,snap_ask,bidask_change_valid,run_state");
  }

string Str1HdrFeatures(void)
  {
   return(STR1_ID_FIELDS+",record_type,sample_seq,mono_us,time_local_pc,time_current_last_known_server,tick_time_msc,ontick_bidask_callback_age_ms,ontick_age_status,collector_observed_quote_age_ms,collector_age_status,stale_gate_age_ms,bid,ask,spread_ticks,displacement_ticks,persistence,velocity_ticks_per_second,lookback_elapsed_ms,rms_mid_move_ticks,max_intertick_gap_ms,sample_ticks,direction,quality_candidate,reason,raw_score,copy_sync_error,collector_fault,invalid_quote_seen,live_quote_seen,backlog_pending,candidate_status,candidate_direction,candidate_signal_id,candidate_reason_code,candidate_reason,risk_review_eligible,intent_bridge_status,intent_id,intent_bridge_reason_code");
  }

string Str1HdrPolls(void)
  {
   return(STR1_ID_FIELDS+",poll_id,phase,poll_start_us,poll_end_us,from_msc,request_capacity,aggregate_tick_limit,copied_count,api_error,batch_full,status,outcome,skipped_prefix,new_records,backlog_pending,terminal_connected,symbol_synchronized,connection_state,recovery_state,range_to_msc,recovered_records,range_calls,range_splits,range_max_depth,connection_transitions_observed");
  }

string Str1HdrSnapshot(void)
  {
   return(STR1_ID_FIELDS+",section,property,value,availability,retrieval_error");
  }

string Str1HdrSummary(void)
  {
   return(STR1_ID_FIELDS+",run_status,invalid_reason,armed_ever,stop_reason,elapsed_us,terminal_build,warmup_records,raw_accepted,raw_written,callbacks_accepted,callbacks_written,feature_rows_accepted,feature_rows_written,poll_rows_accepted,poll_rows_written,event_rows_accepted,event_rows_written,queue_overflow_total,write_failures_total,field_mismatch_total,raw_queue_capacity,raw_queue_high_water,full_batches,backlog_events,backlog_max_ms,quote_sequence_last,counters_match,final_flush_complete,bid_flag_without_change,bid_change_without_flag,ask_flag_without_change,ask_change_without_flag,unknown_flag_rows,flag_uncomparable_rows,data_quality_status,disconnect_events,reconnect_events,disconnected_duration_us,symbol_unsync_events,symbol_sync_restored_events,history_timeout_count,recovery_attempts,recovery_failures,recovered_records_total,range_requests_total,range_splits_total,range_failures_total,range_max_depth_seen,range_max_ticks_per_leaf,range_max_total_ticks,range_max_requests_per_poll");
  }

// ---- CopyTicksRange exporter schemas: row layouts unchanged in STR1_SCHEMA_4.2; ten identity fields precede every row. ----
#define STR1_EXPORT_ID_FIELDS "build_id,schema_version,export_id,source_run_id,tester_id,broker_profile,company,server,account_mode,symbol"

string Str1HdrExportTicks(void)
  {
   return(STR1_EXPORT_ID_FIELDS+",chunk_id,chunk_from_msc,chunk_to_msc,export_seq,ms_ordinal,tick_time,tick_time_msc,flags,bid,ask,last,volume,volume_real");
  }

string Str1HdrExportChunks(void)
  {
   return(STR1_EXPORT_ID_FIELDS+",chunk_id,parent_chunk_id,depth,chunk_from_msc,chunk_to_msc,attempts,copied,api_error,status,written_rows");
  }

string Str1HdrExportSummary(void)
  {
   return(STR1_EXPORT_ID_FIELDS+",req_from_msc,req_to_msc,first_exported_msc,last_exported_msc,result,chunks_total,chunks_failed,api_calls,max_api_calls,max_split_depth,rows_written,incomplete_reason,terminal_build");
  }

#endif // TICKSCALPER_HEADERS_MQH
