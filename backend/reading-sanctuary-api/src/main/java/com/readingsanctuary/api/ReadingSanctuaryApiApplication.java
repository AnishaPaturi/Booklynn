package com.readingsanctuary.api;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
public class ReadingSanctuaryApiApplication {

	public static void main(String[] args) {
		SpringApplication.run(ReadingSanctuaryApiApplication.class, args);
	}

}
