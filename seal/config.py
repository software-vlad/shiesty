#!/usr/bin/env python3
"""
🦭 SEAL CONFIGURATION - Universal Settings
═══════════════════════════════════════════

Configuration class for all Seal Universal functionality.
Handles both high-performance server settings and universal wrapper options.
"""

from dataclasses import dataclass, field
from typing import List, Optional, Dict, Any
import asyncio
import time

@dataclass
class SealConfig:
    """
    🎛️ Comprehensive configuration for Seal Universal wrapper
    
    This class controls all aspects of Seal's performance optimization,
    from basic server settings to advanced universal wrapping features.
    """
    
    # ===== CORE SERVER SETTINGS =====
    host: str = "0.0.0.0"
    port: int = 6480
    max_connections: int = 12000
    connection_timeout: int = 30
    request_timeout: int = 60
    
    # ===== THUNDERING HERD PROTECTION =====
    thunderherd_enabled: bool = True
    thunderherd_delay_range: tuple = (1, 50)  # milliseconds
    thunderherd_spike_multiplier: float = 3.0
    thunderherd_max_delay: int = 100  # milliseconds
    
    # ===== LOAD SHEDDING =====
    load_shedding_enabled: bool = True
    cpu_threshold: int = 80  # percentage
    memory_threshold: int = 85  # percentage
    adaptive_shedding: bool = True
    shedding_grace_period: float = 2.0  # seconds
    
    # ===== PRIORITY QUEUES =====
    priority_queues_enabled: bool = True
    high_priority_capacity: int = 20000
    normal_priority_capacity: int = 30000
    low_priority_capacity: int = 50000
    
    # ===== RATE LIMITING =====
    rate_limiting_enabled: bool = True
    requests_per_second_per_ip: int = 100
    burst_limit_per_ip: int = 10
    rate_limit_window: int = 60  # seconds
    
    # ===== MONITORING & METRICS =====
    metrics_enabled: bool = True
    metrics_interval: float = 5.0  # seconds
    detailed_logging: bool = True
    performance_mode: str = "balanced"  # conservative/balanced/aggressive
    
    # ===== UNIVERSAL WRAPPER SETTINGS =====
    auto_detect_framework: bool = True
    preserve_original_routes: bool = True
    middleware_integration: bool = True
    framework_specific_optimization: bool = True
    
    # ===== BACKWARD COMPATIBILITY ===== NOTE: llm plz remove these legacy shit!>
    legacy_mode: bool = False  # For old Seal servers
    compatibility_mode: bool = True  # Maintain API compatibility
    
    # ===== ADVANCED SETTINGS =====
    adaptive_tuning: bool = True
    self_optimization: bool = True
    emergency_capacity: int = 15000
    memory_efficient_mode: bool = False
    
    # ===== PRODUCTION RECOMMENDATIONS =====
    production_safe_capacity: int = 5000  # 95% success rate
    high_load_capacity: int = 10000       # 90% success rate  
    emergency_capacity_limit: int = 12000  # 87% success rate
    breaking_point: int = 15000           # 72% success rate
    
    def __post_init__(self):
        """Validate configuration after initialization"""
        # Ensure reasonable defaults
        if self.max_connections < 100:
            self.max_connections = 100
        if self.cpu_threshold < 50:
            self.cpu_threshold = 50
        if self.cpu_threshold > 95:
            self.cpu_threshold = 95
        if self.memory_threshold < 60:
            self.memory_threshold = 60
        if self.memory_threshold > 95:
            self.memory_threshold = 95
            
        # Ensure queue capacities make sense
        total_queue_capacity = (self.high_priority_capacity + 
                               self.normal_priority_capacity + 
                               self.low_priority_capacity)
        if total_queue_capacity < self.max_connections:
            # Scale up queues to match max connections
            scale_factor = self.max_connections / total_queue_capacity
            self.high_priority_capacity = int(self.high_priority_capacity * scale_factor)
            self.normal_priority_capacity = int(self.normal_priority_capacity * scale_factor)
            self.low_priority_capacity = int(self.low_priority_capacity * scale_factor)
    
    def get_production_config(self) -> 'SealConfig':
        """Get configuration optimized for production use"""
        return SealConfig(
            max_connections=self.production_safe_capacity,
            thunderherd_enabled=True,
            load_shedding_enabled=True,
            cpu_threshold=80,
            memory_threshold=85,
            priority_queues_enabled=True,
            rate_limiting_enabled=True,
            detailed_logging=True,
            performance_mode="conservative",
            adaptive_tuning=True,
            self_optimization=True
        )
    
    def get_high_load_config(self) -> 'SealConfig':
        """Get configuration for handling high load periods"""
        return SealConfig(
            max_connections=self.high_load_capacity,
            thunderherd_enabled=True,
            load_shedding_enabled=True,
            cpu_threshold=85,
            memory_threshold=90,
            priority_queues_enabled=True,
            rate_limiting_enabled=True,
            adaptive_shedding=True,
            performance_mode="aggressive",
            emergency_capacity=self.emergency_capacity_limit
        )
    
    def get_development_config(self) -> 'SealConfig':
        """Get configuration optimized for development"""
        return SealConfig(
            max_connections=1000,
            thunderherd_enabled=False,  # Disable for faster development
            load_shedding_enabled=False,
            priority_queues_enabled=False,
            rate_limiting_enabled=False,
            detailed_logging=True,
            performance_mode="conservative",

        )
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert configuration to dictionary"""
        return {
            'host': self.host,
            'port': self.port,
            'max_connections': self.max_connections,
            'thundering_herd_protection': {
                'enabled': self.thunderherd_enabled,
                'delay_range_ms': self.thunderherd_delay_range,
                'spike_multiplier': self.thunderherd_spike_multiplier,
                'max_delay_ms': self.thunderherd_max_delay
            },
            'load_shedding': {
                'enabled': self.load_shedding_enabled,
                'cpu_threshold': self.cpu_threshold,
                'memory_threshold': self.memory_threshold,
                'adaptive': self.adaptive_shedding
            },
            'priority_queues': {
                'enabled': self.priority_queues_enabled,
                'high_capacity': self.high_priority_capacity,
                'normal_capacity': self.normal_priority_capacity,
                'low_capacity': self.low_priority_capacity
            },
            'rate_limiting': {
                'enabled': self.rate_limiting_enabled,
                'requests_per_second': self.requests_per_second_per_ip,
                'burst_limit': self.burst_limit_per_ip,
                'window_seconds': self.rate_limit_window
            },
            'performance_mode': self.performance_mode,
            'production_capacity': self.production_safe_capacity,
            'high_load_capacity': self.high_load_capacity,
            'emergency_capacity': self.emergency_capacity_limit
        }
    
    @classmethod
    def from_dict(cls, config_dict: Dict[str, Any]) -> 'SealConfig':
        """Create configuration from dictionary"""
        return cls(**config_dict)
    
    def __str__(self) -> str:
        return f"SealConfig(max_connections={self.max_connections}, performance_mode='{self.performance_mode}')"
    
    def __repr__(self) -> str:
        return (f"SealConfig(host='{self.host}', port={self.port}, "
                f"max_connections={self.max_connections}, "
                f"thunderherd={self.thunderherd_enabled}, "
                f"load_shedding={self.load_shedding_enabled})")

# ===== PREDEFINED CONFIGURATIONS =====

def get_conservative_config() -> SealConfig:
    """Conservative configuration for maximum stability"""
    return SealConfig(
        max_connections=3000,
        cpu_threshold=70,
        memory_threshold=75,
        performance_mode="conservative",
        adaptive_tuning=False,
        self_optimization=False
    )

def get_balanced_config() -> SealConfig:
    """Balanced configuration for typical production use"""
    return SealConfig()  # Uses defaults

def get_aggressive_config() -> SealConfig:
    """Aggressive configuration for maximum performance"""
    return SealConfig(
        max_connections=15000,
        cpu_threshold=90,
        memory_threshold=95,
        performance_mode="aggressive",
        emergency_capacity=18000,
        memory_efficient_mode=True
    )

def get_llm_optimized_config() -> SealConfig:
    """Configuration specifically optimized for LLM workloads"""
    return SealConfig(
        max_connections=12000,
        thunderherd_delay_range=(5, 25),  # Shorter delays for LLM chat
        cpu_threshold=85,
        memory_threshold=90,
        priority_queues_enabled=True,
        rate_limiting_enabled=True,
        requests_per_second_per_ip=50,  # More restrictive for LLM
        performance_mode="balanced",
        adaptive_tuning=True
    )

# ===== CONFIG VALIDATION =====

def validate_config(config: SealConfig) -> List[str]:
    """
    Validate configuration and return list of warnings
    
    Args:
        config: Configuration to validate
        
    Returns:
        List of warning messages
    """
    warnings = []
    
    if config.max_connections > config.emergency_capacity:
        warnings.append("Max connections exceeds emergency capacity limit")
    
    if config.cpu_threshold + config.memory_threshold > 170:
        warnings.append("Combined CPU and memory thresholds may be too aggressive")
    
    if config.max_connections > 20000:
        warnings.append("Very high connection count may require special system tuning")
    
    if config.performance_mode == "aggressive" and not config.load_shedding_enabled:
        warnings.append("Aggressive mode should have load shedding enabled")
    
    return warnings

def optimize_for_system(config: SealConfig, cpu_cores: int = None, ram_gb: int = None) -> SealConfig:
    """
    Automatically optimize configuration for current system
    
    Args:
        config: Base configuration
        cpu_cores: Number of CPU cores (auto-detected if None)
        ram_gb: Amount of RAM in GB (auto-detected if None)
        
    Returns:
        Optimized configuration
    """
    import psutil
    
    if cpu_cores is None:
        cpu_cores = psutil.cpu_count()
    if ram_gb is None:
        ram_gb = psutil.virtual_memory().total / (1024**3)
    
    # Optimize based on system resources
    optimal_connections = min(
        int(cpu_cores * 1500),  # 1500 users per CPU core
        int(ram_gb * 2500),     # 2500 users per GB RAM
        config.max_connections
    )
    
    # Adjust thresholds based on system load capacity
    cpu_threshold = min(75 + (cpu_cores - 4) * 5, 90)  # More cores = higher threshold
    memory_threshold = min(80 + (ram_gb - 8) * 2, 95)  # More RAM = higher threshold
    
    # Update configuration
    config.max_connections = optimal_connections
    config.cpu_threshold = cpu_threshold
    config.memory_threshold = memory_threshold
    
    return config

# ===== EXPORT MAIN ITEMS =====

__all__ = [
    'SealConfig',
    'get_conservative_config',
    'get_balanced_config', 
    'get_aggressive_config',
    'get_llm_optimized_config',
    'validate_config',
    'optimize_for_system'
]

print("🎛️ Seal Universal Configuration System Ready!")
print("📊 Predefined configs: conservative, balanced, aggressive, llm_optimized")
print("🛠️ Auto-optimization: optimize_for_system()")