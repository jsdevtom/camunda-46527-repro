package com.example.camunda46527repro

import io.camunda.process.test.api.CamundaSpringProcessTest
import org.junit.jupiter.api.Test
import org.springframework.boot.test.context.SpringBootTest

@SpringBootTest(properties = ["camunda.client.enabled=true"])
@CamundaSpringProcessTest
class Camunda46527ReproApplicationTests {

    @Test
    fun startsCamundaProcessTestRuntime() {}

}
