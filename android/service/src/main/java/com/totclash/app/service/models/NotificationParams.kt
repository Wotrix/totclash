package com.totclash.app.service.models

data class NotificationParams(
    val title: String = "TotClash",
    val stopText: String = "STOP",
    val onlyStatisticsProxy: Boolean = false,
    val showStopAction: Boolean = true,
)
