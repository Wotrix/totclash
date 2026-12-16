
-keep class com.totclash.app.models.** { *; }

-keep class com.totclash.app.service.models.** { *; }

# Gson serializes the observation and its run identity by field name.
-keep class com.totclash.app.ServiceStateMachine$Observation { *; }
-keep class com.totclash.app.common.RunId { *; }
